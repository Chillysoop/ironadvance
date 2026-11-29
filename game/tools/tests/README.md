# Test scenarios

`tools/test_runner.gd` is the `Tester` autoload. It used to be one 580 KB file. It is now a chain of
scripts, each extending the one before it, so every helper and scenario is still a method of the
same object and nothing calls across objects:

    base.gd  <-  t01_ui_tutorial.gd  <-  t02_aliens_soldat.gd  <-  ...  <-  t08_bosses.gd  <-  ../test_runner.gd

- `base.gd`: every variable and constant, and the helpers (shot, until, check, ground_unit, the bot).
- `tNN_*.gd`: the scenarios, grouped roughly by area. Line 2 of each file lists what it holds.
- `../test_runner.gd`: reads the `--iatest` arguments and holds the `match scenario:` table.

Adding a scenario: write `func my_test()` in the part that fits (or the last one), and add its arm
to the `match scenario:` table in `../test_runner.gd`. A part can call anything in the parts before
it and in `base.gd`, never a later part. A helper that several parts share goes in `base.gd`, and
new member variables always go in `base.gd`.
