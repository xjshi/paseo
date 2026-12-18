#!/usr/bin/env bash
set -euo pipefail
traces=$(cd "$(dirname "$0")" && pwd)
cd packages/app/modules/paseo-terminal/ios
{ cat TerminalInputState.swift; cat <<'SWIFT'
let log = try String(contentsOfFile: CommandLine.arguments[1], encoding: .utf8)
var active = false
var state = TerminalInputState()
var changes = 0, rounds = 0, messages = 0
for line in log.components(separatedBy: "\n") {
  if line.hasPrefix("BEGIN ") {
    state = TerminalInputState()
    active = !line.hasPrefix("BEGIN -")
    if active { rounds += 1 }
  }
  if line.hasPrefix("end ") { active = false }
  guard active && line.hasPrefix("change text=[") else {continue}
  changes += 1
  let segments = line.dropFirst("change text=[".count).dropLast().components(separatedBy: "] marked=[")
  precondition(segments.count == 2 && segments[0] == segments[1])
  let value = segments[0]
  if let edit = state.update(value, marked: NSRange(location: 0, length: value.utf16.count)) {
    precondition(edit == TerminalInputState.Edit(.composition, composing: true))
    messages += 1
  }
}
print("Preedit-only trace: \(rounds) rounds, \(changes) changes, \(messages) composition starts, zero edits")
precondition((rounds, changes, messages) == (676,1692,676))
state = TerminalInputState()
let selected = try String(contentsOfFile: CommandLine.arguments[2], encoding: .utf8)
var emitted = [TerminalInputState.Edit]()
for line in selected.components(separatedBy:"\n") {
  guard line.hasPrefix("change ") || line.hasPrefix("unmark ") else { continue }
  let data = line.components(separatedBy:"text=[")[1].dropLast().components(separatedBy:"] marked=[")
  let marked = data[1]=="none" ? nil : NSRange(location:0, length: data[1].utf16.count)
  if let edit = state.update(data[0], marked: marked) { emitted.append(edit) }
}
print("Selection trace:", emitted)
precondition(emitted == [.init(.composition,composing:true), .init(.edit,inserted:"现在")])
state = TerminalInputState()
let old = state.update("already", marked:nil)
let crosses = state.update("alread", marked:NSRange(location:2,length:4))
let revised = state.update("al预编辑", marked:NSRange(location:2,length:3))
let ended = state.update("al新", marked:nil)
let append = state.update("al新!", marked:nil)
let next = state.update("al新!xm", marked:NSRange(location:4,length:2))
let commit = state.update("al新!先", marked:nil)
precondition(old == .init(.edit, inserted:"already"))
precondition(crosses == .init(.invalidate,composing:true))
precondition(revised == nil && ended == .init(.invalidate))
precondition(append == .init(.edit, inserted:"!"))
precondition(next == .init(.composition,composing:true))
precondition(commit == .init(.edit, inserted:"先"))
print("Mark overlapping an old word:", [old, crosses, revised, ended, append, next, commit].compactMap { $0 })
SWIFT
} | xcrun swift - "$traces/preedit.txt" "$traces/selection.txt"
