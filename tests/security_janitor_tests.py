# The security janitor's script (scripts/security_janitor.py, .claude/skills/security-janitor/SKILL.md; Holger, 23 Dec
# 2026): planted fakes found and never printed, accepted findings dropped, what was read once stays open, the subject in
# turn. gitleaks and zizmor aren't on GitHub's test machines: they are stand-ins here, and the janitor's own selftest
# runs the real ones every night. Run by run_tests.py, which defines check() and REPO.
import contextlib as _cl
import importlib.util as _ilu
import io as _io
import json as _json
import tempfile as _tf

_spec = _ilu.spec_from_file_location("security_janitor", os.path.join(REPO, "scripts", "security_janitor.py"))
sj = _ilu.module_from_spec(_spec)
_spec.loader.exec_module(sj)

# The planted fakes, without the two scanners others write
sj.gitleaks = lambda found, area, args, strip="": found.add(area, "x:1", "secret (github-pat)", "x") if area == "releases" else None
sj.zizmor = lambda found, folder: found.add("workflows", "bad.yml:6", "workflow (template-injection)", "x")
check(sj.selftest() == [], "security janitor: every planted fake is found where it is, none is printed", sj.selftest())
_privacy, sj.privacy_findings = sj.privacy_findings, lambda path, text: []
_blind = sj.selftest()
check("missed: email address in website" in _blind and "missed: token or key in github" in _blind,
      "security janitor: a pattern that finds nothing fails the night", _blind)
sj.privacy_findings = _privacy
_line = sj.Findings.add
sj.Findings.add = lambda self, area, place, kind, match: _line(self, area, place + " " + match, kind, match)
check(any(m.startswith("printed: ") for m in sj.selftest()), "security janitor: a match that would be printed fails the night")
sj.Findings.add = _line

# A finding's ID: the same match in another area is another finding; case and place change nothing
_f = sj.Findings()
_words = sj.words_pattern(["# a comment", "Mia Sample", "", "Mia"])
_f.text("github", "issues/1.txt", "hello\nMIA SAMPLE and miami, mia sample\n", _words)
_f.text("website", "index.html", "Mia Sample", _words)
check(len(_f.by_id) == 2 and sorted((f["area"], f["count"], f["places"]) for f in _f.by_id.values())
      == [("github", 2, ["issues/1.txt:2"]), ("website", 1, ["index.html:1"])],
      "security janitor: private words are whole words in any case, one finding per area with its places", _f.by_id)
check(sj.words_pattern(["# only a comment"]) is None, "security janitor: an empty list of private words is no pattern")

# New, still open, gone; an accepted one is never said again
_lines, _now = sj.report(_f, {}, {}, "2026-12-23")
_ids = {f["area"]: fid for fid, f in _f.by_id.items()}
check(_lines[0] == "New: 2" and "Still open: 0" in _lines and set(_now) == set(_ids.values()),
      "security janitor: the first night's findings are new", _lines)
_lines, _now2 = sj.report(_f, {"findings": _now}, {_ids["website"]: "his own page"}, "2026-12-24")
check(_lines[0] == "New: 0" and "Still open: 1" in _lines and "Gone or accepted: 1" in _lines
      and _now2 == {_ids["github"]: dict(_now[_ids["github"]], first="2026-12-23")},
      "security janitor: an accepted finding is dropped, an open one keeps its first night", _lines)
_lines, _now3 = sj.report(sj.Findings(), {"findings": _now}, {}, "2026-12-25")
check(set(_now3) == {_ids["github"]} and "Gone or accepted: 1" in _lines,
      "security janitor: a finding in a place read only once stays open, one gone from the website is gone", _lines)

# The history: only what was added, at its commit and file, commit messages too
_f = sj.Findings()
_mail = "bo" + "@fake-mail.net"
sj.scan_history(_f, "commit aaaaaaaabbbb\nAuthor: x\n\n    Mail %s\n\ndiff --git a/a.lua b/a.lua\n--- a/a.lua\n+++ b/a.lua\n"
                "-- old %s\n+x = 1\ncommit ccccccccdddd\n\n+++ b/b.lua\n+-- other%s\n" % (_mail, _mail, _mail), None)
check(sorted(p for f in _f.by_id.values() for p in f["places"]) == ["aaaaaaaa message", "cccccccc b.lua"],
      "security janitor: a finding in the history names its commit and file", _f.by_id)

# Pictures: what they say besides their pixels
_png = b"\x89PNG\r\n\x1a\n" + b"\0\0\0\x02IHDRxx\0\0\0\0" + b"\0\0\0\x01eXIfx\0\0\0\0"
_jpg = b"\xff\xd8\xff\xe0\0\x04JF\xff\xe1\0\x04Ex\xff\xda\0\x02"
check(sj.picture_data(_png) == ["eXIf"] and sj.picture_data(_jpg) == ["Exif"] and sj.picture_data(b"text") == [],
      "security janitor: a picture's Exif, comments and texts are found, its other parts aren't")

# A stranger's file name can't leave the folder; the state can't lie in the repository
with _tf.TemporaryDirectory() as _d:
    _state, _out = os.path.join(_d, "s"), os.path.join(_d, "o")
    os.makedirs(_state)
    os.makedirs(_out)
    sj.store(_out, "collected.json", {"cursor": {}, "failed": {}})
    sj.store(_out, "findings.json", _now)
    with _cl.redirect_stdout(_io.StringIO()):
        sj.main(["mark", _state, _out, "--fixed", _ids["github"]])
    check(_json.load(open(os.path.join(_state, "accepted.json"))) == {}
          and set(_json.load(open(os.path.join(_state, "state.json")))["findings"]) == {_ids["website"]},
          "security janitor: a fixed finding leaves the open ones and isn't accepted, so it is new when it comes back")
with _tf.TemporaryDirectory() as _d:
    sj.save(os.path.join(_d, "out"), "logs/../../../evil/..\\x.txt", "x")
    _saved = [os.path.relpath(os.path.join(p, f), _d) for p, _, fs in os.walk(_d) for f in fs]
    check(_saved == ["out/logs/evil/.._x.txt"], "security janitor: a zip's or a stranger's file name stays in the folder", _saved)
    try:
        sj.main(["scan", REPO, _d])
        check(False, "security janitor: a state folder in the repository is refused")
    except SystemExit as e:
        check("outside the repository" in str(e), "security janitor: a state folder in the repository is refused", str(e))
    # mark: the cursors move only for what was read, an accepted finding leaves the open ones
    _state, _out = os.path.join(_d, "state"), os.path.join(_d, "night")
    os.makedirs(_state)
    os.makedirs(_out)
    sj.store(_state, "state.json", {"since": "before", "run": 5, "named_until": 352})
    sj.store(_out, "collected.json", {"cursor": {"run": 9}, "failed": {"issues and pull requests": "no answer"}})
    sj.store(_out, "findings.json", _now)
    with _cl.redirect_stdout(_io.StringIO()):
        sj.main(["mark", _state, _out, "--accept", _ids["website"], "his own page", "--subject", "pictures"])
    _s, _a = _json.load(open(os.path.join(_state, "state.json"))), _json.load(open(os.path.join(_state, "accepted.json")))
    check(_s["since"] == "before" and _s["run"] == 9 and _s["named_until"] == 352 and set(_s["findings"]) == {_ids["github"]}
          and _a == {_ids["website"]: "his own page"} and _s["subject"] == "pictures" and len(_s["subjects"]["pictures"]) == 40,
          "security janitor: mark remembers what was read and found; a place that wasn't read is read again", _s)

# One subject a night in turn, the first that changed since its look
_changes = {None: ["Comm.lua", "docs/site/index.html"], "c1": [], "c2": ["AllSet-Tests/SelfTest.lua"], "c3": ["docs/PROTOCOL.md"]}
_first = sj.subject({}, _changes.get)
check(_first == ("messages from other players", ["Comm.lua"]), "security janitor: the first night's subject", _first)
_next = sj.subject({"messages from other players": "c1"}, _changes.get, "messages from other players")
check(_next == ("the website", ["docs/site/index.html"]), "security janitor: a subject nothing changed in is passed over", _next)
_looked = {n: "c1" for n, _ in sj.SUBJECTS}
check(sj.subject(dict(_looked, **{"messages from other players": "c2"}), _changes.get) is None,
      "security janitor: no subject when nothing changed; AllSet-Tests' files aren't the messages'")
check(sj.subject(dict(_looked, **{"what it shares": "c3"}), _changes.get, "the website")[0] == "what it shares",
      "security janitor: the subject goes on from the last one")
