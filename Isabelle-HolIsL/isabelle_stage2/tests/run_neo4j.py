"""Run the conformance tests exported by Dump.thy (part_*.json) on a running Neo4j.

Every test that creates data runs inside an explicit transaction that is
rolled back, so the database is left unchanged.

  isabelle build -d .. -d . OCL_Cypher_Tests      # writes part_*.json
  NEO4J_PASSWORD=... python run_neo4j.py [--cypher 5 25] [--http http://127.0.0.1:7474] [--db neo4j]

Three groups:
  unit     RETURN e: expected outcome proved in UnitTests.thy (unit_tests_hold);
           expected None = the semantics makes no claim (only reported)
  clause   clause-level behaviour; the expected result is the one of the cited lemma
           of CypherSemantics.thy (or derived from the named definition)
  e2e      generated violation query (compile) on the built graph (build);
           expected = violations_list (OCL semantics), which equals the
           formal Cypher result by query_correct / build_represents
"""
import argparse
import base64
import json
import os
import sys
import time
import urllib.error
import urllib.request
from collections import Counter
from fractions import Fraction
from pathlib import Path

HERE = Path(__file__).resolve().parent


class Neo4j:
    def __init__(self, http, db, user, password):
        self.base = f"{http.rstrip('/')}/db/{db}/tx"
        tok = base64.b64encode(f"{user}:{password}".encode()).decode()
        self.headers = {"Authorization": "Basic " + tok, "Content-Type": "application/json",
                        "Accept": "application/json"}

    def _req(self, method, url, body=None):
        data = json.dumps(body).encode() if body is not None else None
        req = urllib.request.Request(url, data=data, headers=self.headers, method=method)
        try:
            with urllib.request.urlopen(req, timeout=60) as r:
                raw = r.read()
        except urllib.error.HTTPError as e:
            raw = e.read()
        return json.loads(raw) if raw else {}

    @staticmethod
    def _stmts(qs):
        return {"statements": [{"statement": q, "resultDataContents": ["row"]} for q in qs]}

    def run_rollback(self, qs):
        """Run statements in a new transaction, then roll it back."""
        resp = self._req("POST", self.base, self._stmts(qs))
        commit = resp.get("commit")
        if commit:  # transaction still open: roll back
            self._req("DELETE", commit[: -len("/commit")])
        return resp

    def run_autocommit(self, qs):
        return self._req("POST", self.base + "/commit", self._stmts(qs))


def rows_of(result):
    return [d["row"] for d in result["data"]]


def err_str(resp):
    es = resp.get("errors") or []
    return "; ".join(f"{e.get('code', '').split('.')[-1]}: {e.get('message', '')[:160]}" for e in es)


def matches(exp, got):
    t = exp["t"]
    if t == "null":
        return got is None
    if t == "bool":
        return isinstance(got, bool) and got == exp["v"]
    if t == "int":
        return isinstance(got, int) and not isinstance(got, bool) and got == int(exp["v"])
    if t == "float":
        return isinstance(got, float) and Fraction(got) == Fraction(exp["v"])
    if t == "str":
        return isinstance(got, str) and got == exp["v"]
    if t == "list":
        return (isinstance(got, list) and len(got) == len(exp["v"])
                and all(matches(e, g) for e, g in zip(exp["v"], got)))
    return False


def show(exp):
    t = exp["t"]
    if t in ("null", "none"):
        return t
    if t == "list":
        return "[" + ", ".join(show(e) for e in exp["v"]) + "]"
    if t == "float":
        return f"{float(Fraction(exp['v']))} (float)"
    return json.dumps(exp["v"]) + ("" if t != "int" else " (int)")


def pyshow(v):
    if isinstance(v, float):
        return f"{v} (float)"
    if isinstance(v, bool):
        return json.dumps(v)
    if isinstance(v, int):
        return f"{v} (int)"
    return json.dumps(v)


# ---------------------------------------------------------------- unit tests

def run_unit(db, ver, unit):
    res = {"pass": [], "fail": [], "noclaim": []}
    for t in unit:
        q = f"CYPHER {ver} {t['query']}"
        resp = db.run_autocommit([q])
        if resp.get("errors"):
            got, gs = None, "ERROR " + err_str(resp)
        else:
            rows = rows_of(resp["results"][0])
            got = rows[0][0] if len(rows) == 1 else rows
            gs = pyshow(got)
        exp = t["expect"]
        if exp["t"] == "none":
            res["noclaim"].append((t["name"], t["query"], gs))
        elif not resp.get("errors") and matches(exp, got):
            res["pass"].append(t["name"])
        else:
            res["fail"].append((t["name"], t["query"], show(exp), gs))
    return res


# -------------------------------------------------------------- clause tests

def perm_of(xs, ys):
    return isinstance(xs, list) and Counter(map(json.dumps, xs)) == Counter(map(json.dumps, ys))


CLAUSE = [
    dict(name="aggregation_on_empty_table", lemma="cypher_aggregation_on_empty_table",
         query="UNWIND [] AS x RETURN count(*) AS n, collect(x) AS xs",
         check=lambda rows: rows == [[0, []]]),
    dict(name="grouping_on_empty_table", lemma="cypher_aggregation_on_empty_table",
         query="UNWIND [] AS k RETURN k AS k, count(*) AS n",
         check=lambda rows: rows == []),
    dict(name="collect_any_order", lemma="cypher_collect_any_order (each collect: any permutation)",
         query="UNWIND [1, 2] AS x RETURN collect(x) AS xs, collect(x) AS ys",
         check=lambda rows: len(rows) == 1 and perm_of(rows[0][0], [1, 2]) and perm_of(rows[0][1], [1, 2])),
    dict(name="distinct_1_and_1.0", lemma="cypher_distinct_numbers_unspecified (= {None}: no claim)",
         query="UNWIND [1, 1.0] AS x RETURN DISTINCT x AS y", check=None),
    dict(name="optional_match_without_match", lemma="cypher_optional_match_without_match",
         query="OPTIONAL MATCH (n:`IsaNoSuchLabel`) RETURN n AS n",
         check=lambda rows: rows == [[None]]),
    dict(name="match_without_match", lemma="cypher_optional_match_without_match",
         query="MATCH (n:`IsaNoSuchLabel`) RETURN n AS n",
         check=lambda rows: rows == []),
    dict(name="optional_match_then_collect", lemma="match_clause_in (null_ext) + agg_value_in (nulls dropped)",
         query="OPTIONAL MATCH (o:`IsaNoSuchLabel`) WITH collect(o) AS c RETURN c AS c",
         check=lambda rows: rows == [[[]]]),
    dict(name="match_wrong_kind", lemma="cypher_match_wrong_kind (= {None}: no claim)",
         query="WITH 1 AS n MATCH (n) RETURN n AS m", check=None),
    dict(name="reject_duplicate_column", lemma="cypher_semantic_errors (not query_wf)",
         query="RETURN 1 AS x, 2 AS x", check="error"),
    dict(name="reject_undefined_variable", lemma="cypher_semantic_errors (not query_wf)",
         query="RETURN n AS x", check="error"),
    dict(name="reject_unwind_redeclared", lemma="cypher_semantic_errors (not query_wf)",
         query="UNWIND [] AS x UNWIND [] AS x RETURN x AS x", check="error"),
    dict(name="accept_comprehension_shadowing", lemma="cypher_semantic_errors (query_wf)",
         query="UNWIND [] AS x RETURN [x IN x] AS y", check=lambda rows: rows == []),
    dict(name="count_and_collect_skip_null", lemma="agg_value_in (count(e)/collect(e) drop null), count(*)",
         query="UNWIND [1, null, 2] AS x RETURN count(x) AS c, count(*) AS s, size(collect(x)) AS n",
         check=lambda rows: rows == [[2, 3, 2]]),
    dict(name="grouping_keys", lemma="aggregate_in",
         query="UNWIND [1, 1, 2] AS x RETURN x AS k, count(*) AS n",
         check=lambda rows: sorted(rows) == [[1, 2], [2, 1]]),
    dict(name="with_where", lemma="clause_sem_in CWith + cwhere_in",
         query="UNWIND [1, 2, 3] AS x WITH x AS y WHERE y > 1 RETURN y AS y",
         check=lambda rows: sorted(rows) == [[2], [3]]),
    dict(name="where_null_drops_row", lemma="cwhere_in (null = false)",
         query="UNWIND [1, null] AS x WITH x AS y WHERE y > 0 RETURN y AS y",
         check=lambda rows: rows == [[1]]),
    dict(name="return_distinct", lemma="project_in (dedup)",
         query="UNWIND ['a', 'b', 'a'] AS x RETURN DISTINCT x AS y",
         check=lambda rows: sorted(rows) == [["a"], ["b"]]),
    dict(name="relationship_type_predicate", lemma="cypher_relationship_type_predicate",
         setup="CREATE (:`IsaA`)-[:`ISA_T`]->(:`IsaA`)",
         query="MATCH (:`IsaA`)-[r]->(:`IsaA`) RETURN (r:`ISA_T`) AS t, (r:`ISA_U`) AS u",
         check=lambda rows: rows == [[True, False]]),
    dict(name="pattern_comprehension_one_row_per_relationship", lemma="matches / EPatComp",
         setup="CREATE (a:`IsaA` {k: 1}), (b:`IsaA` {k: 2}), (a)-[:`ISA_R`]->(b), (a)-[:`ISA_R`]->(b)",
         query="MATCH (s:`IsaA`) WHERE s.k = 1 RETURN [(s)-[:`ISA_R`]->(t) | t.k] AS ks",
         check=lambda rows: rows == [[[2, 2]]]),
    dict(name="pattern_comprehension_incoming", lemma="ends DIn",
         setup="CREATE (a:`IsaA` {k: 1})-[:`ISA_R`]->(b:`IsaA` {k: 2})",
         query="MATCH (t:`IsaA`) WHERE t.k = 2 RETURN [(t)<-[:`ISA_R`]-(s) | s.k] AS ks",
         check=lambda rows: rows == [[[1]]]),
    dict(name="relationship_isomorphism", lemma="match_hops (used relationships)",
         setup="CREATE (:`IsaA`)-[:`ISA_R`]->(:`IsaA`)",
         query="MATCH (x)-[r1:`ISA_R`]->(y), (x)-[r2:`ISA_R`]->(y) RETURN count(*) AS n",
         check=lambda rows: rows == [[0]]),
    dict(name="self_loop_both_directions", lemma="match_hops / ends",
         setup="CREATE (a:`IsaA` {k: 1}), (a)-[:`ISA_R`]->(a)",
         query="MATCH (s:`IsaA`) RETURN [(s)-[:`ISA_R`]->(t) | t.k] AS o, [(s)<-[:`ISA_R`]-(t) | t.k] AS i",
         check=lambda rows: rows == [[[1], [1]]]),
    dict(name="multiple_labels", lemma="node_ok (set ls <= labels)",
         setup="CREATE (:`IsaA`:`IsaB` {k: 1}), (:`IsaA` {k: 2})",
         query="MATCH (n:`IsaA`:`IsaB`) RETURN n.k AS k",
         check=lambda rows: rows == [[1]]),
]


def run_clause(db, ver):
    res = {"pass": [], "fail": [], "noclaim": []}
    for t in CLAUSE:
        q = f"CYPHER {ver} {t['query']}"
        resp = db.run_rollback(([t["setup"]] if "setup" in t else []) + [q])
        err = resp.get("errors")
        rows = None if err else rows_of(resp["results"][-1])
        got = ("ERROR " + err_str(resp)) if err else json.dumps(rows)
        chk = t["check"]
        if chk is None:
            res["noclaim"].append((t["name"], t["query"], got))
        elif chk == "error":
            (res["pass"] if err else res["fail"]).append(
                t["name"] if err else (t["name"], t["query"], "rejected by analysis", got))
        elif not err and chk(rows):
            res["pass"].append(t["name"])
        else:
            res["fail"].append((t["name"], t["query"], t["lemma"], got))
    return res


# ---------------------------------------------------------- end-to-end tests

def violations_of(result):
    return [r[0] for r in rows_of(result)]


def run_e2e(db, ver, e2e, example):
    queries = {(q["sigma"], q["inv"]): q for q in e2e["queries"]}
    expect = {(e["state"], e["inv"]): e["viol"] for e in e2e["expect"]}
    invs = list(dict.fromkeys(q["inv"] for q in e2e["queries"]))
    res = {"pass": 0, "fail": [], "error": [], "nonempty": 0}
    jobs = [(g["sigma"], g["state"], g["create"]) for g in e2e["graphs"]]
    jobs.append(("M0", "sigma0", example["create"]))
    for q in example["invs"]:
        queries[("M0", q["inv"])] = q
        expect[("sigma0", q["inv"])] = q["viol"]
    for sigma, state, create in jobs:
        names = [i["inv"] for i in example["invs"]] if sigma == "M0" else invs
        setup = [create] if create else []
        qs = [f"CYPHER {ver} {queries[(sigma, n)]['query']}" for n in names]
        resp = db.run_rollback(setup + qs)
        outs = {}
        if resp.get("errors"):  # isolate the failing statement(s)
            for n, q in zip(names, qs):
                r1 = db.run_rollback(setup + [q])
                outs[n] = ("ERROR", err_str(r1)) if r1.get("errors") else violations_of(r1["results"][-1])
        else:
            for n, r in zip(names, resp["results"][len(setup):]):
                outs[n] = violations_of(r)
        for n in names:
            exp, got = expect[(state, n)], outs[n]
            case = f"{sigma}/{state}/{n}"
            if isinstance(got, tuple):
                res["error"].append((case, got[1], queries[(sigma, n)]["query"]))
            elif Counter(got) == Counter(exp):
                res["pass"] += 1
                res["nonempty"] += bool(exp)
            else:
                res["fail"].append((case, sorted(exp), sorted(got), queries[(sigma, n)]["query"]))
    return res


def load_cases(path):
    """cases.json, or the parts written by Dump.thy (part_*.json)."""
    if path.exists():
        return json.loads(path.read_text(encoding="utf-8"))
    part = lambda n: json.loads((HERE / f"part_{n}.json").read_text(encoding="utf-8"))
    return {"unit": part("unit"), "example": part("example"),
            "e2e": {"queries": part("queries"), "graphs": part("graphs"), "expect": part("expect")}}


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--cypher", nargs="+", default=["5", "25"])
    ap.add_argument("--http", default=os.environ.get("NEO4J_HTTP", "http://127.0.0.1:7474"))
    ap.add_argument("--db", default=os.environ.get("NEO4J_DB", "neo4j"))
    ap.add_argument("--user", default=os.environ.get("NEO4J_USER", "neo4j"))
    ap.add_argument("--cases", default=str(HERE / "cases.json"))
    ap.add_argument("--report", default=str(HERE / "results.json"))
    ap.add_argument("--groups", nargs="+", default=["unit", "clause", "e2e"])
    a = ap.parse_args()
    pw = os.environ.get("NEO4J_PASSWORD")
    if not pw:
        sys.exit("set NEO4J_PASSWORD")
    need_cases = "unit" in a.groups or "e2e" in a.groups
    cases = load_cases(Path(a.cases)) if need_cases else None
    db = Neo4j(a.http, a.db, a.user, pw)
    before = db.run_autocommit(["MATCH (n) RETURN count(n)"])["results"][0]["data"][0]["row"][0]
    report = {}
    for ver in a.cypher:
        t0 = time.time()
        empty = {"pass": [], "fail": [], "noclaim": []}
        u = run_unit(db, ver, cases["unit"]) if "unit" in a.groups else empty
        c = run_clause(db, ver) if "clause" in a.groups else empty
        e = (run_e2e(db, ver, cases["e2e"], cases["example"]) if "e2e" in a.groups
             else {"pass": 0, "fail": [], "error": [], "nonempty": 0})
        report[ver] = {"unit": u, "clause": c, "e2e": e, "seconds": round(time.time() - t0, 1)}
        print(f"\n===== CYPHER {ver}  ({report[ver]['seconds']} s)")
        print(f"unit   : {len(u['pass'])} pass, {len(u['fail'])} FAIL, {len(u['noclaim'])} no-claim")
        for f in u["fail"]:
            print(f"  FAIL {f[0]}: {f[1]}\n       expected {f[2]}, Neo4j {f[3]}")
        print(f"clause : {len(c['pass'])} pass, {len(c['fail'])} FAIL, {len(c['noclaim'])} no-claim")
        for f in c["fail"]:
            print(f"  FAIL {f[0]}: {f[1]}\n       expected per {f[2]}, Neo4j {f[3]}")
        total = e["pass"] + len(e["fail"]) + len(e["error"])
        print(f"e2e    : {e['pass']}/{total} pass ({e['nonempty']} with violations), "
              f"{len(e['fail'])} FAIL, {len(e['error'])} ERROR")
        for f in e["fail"][:15]:
            print(f"  FAIL {f[0]}: expected {f[1]}, Neo4j {f[2]}")
        for f in e["error"][:15]:
            print(f"  ERROR {f[0]}: {f[1]}")
        if u["noclaim"] or c["noclaim"]:
            print("no-claim cases (semantics = {None}); Neo4j behaviour:")
            for n in u["noclaim"] + c["noclaim"]:
                print(f"  {n[0]}: {n[1]}  ->  {n[2]}")
    after = db.run_autocommit(["MATCH (n) RETURN count(n)"])["results"][0]["data"][0]["row"][0]
    print(f"\nnodes in database before/after: {before}/{after}")
    Path(a.report).write_text(json.dumps(report, indent=1, default=str), encoding="utf-8")
    print(f"report: {a.report}")


if __name__ == "__main__":
    main()
