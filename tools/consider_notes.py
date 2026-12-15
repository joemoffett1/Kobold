"""Quests to consider: the hand-written table (notes/consider.md).

Keyed by quest id. tools/consider.py reads it after deriving the rows and fails with a clear message on a quest
id, zone or row that does not exist. Only two things may be written here:

ADD = { <quest id>: dict(zone="m1436", text="...", other=[ids], side="A" | "H" | None, why="...") }
    a row the rules cannot find (kind "note", origin "owner"); `text` is shown as written, so it must state a fact
    recorded in PLAN.md or seen in game, never one from memory.

DROP = { <quest id>: dict(why="...", row=None | "<row id>") }
    with `row`: silence that one derived row (its id is in tools/out/consider.json, e.g. "m1436:also:64:9");
    without `row`: silence the quest in every row that names it (as the subject or as one of the other quests).
    `why` is required: it goes into the report.

Empty at the start (2026-11-17): no row has been checked in game yet, and nothing here may be written from memory.
"""

ADD = {}

DROP = {}
