- **Code janitor: tests A.** No change for players. Tests 27502 to 27461 lines of code (-41), add-on 27875 lines unchanged, tests' Lua work 13632 million instructions before and after, 4205 checks; one helper each for test setups written out several times (hal_joins, lockdown, reopened, sweep_faults, borin_without and others), names nothing read removed, four check names without their measurements.
- **Code janitor, tried and dropped.** The proof as usual: the three movement test files run on LuaJIT and record another order from run to run, so this run measured them on Lua 5.1.

Notes: reread
