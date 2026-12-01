# OCL-to-Cypher correctness in Isabelle/HOL

This directory contains the Isabelle/HOL formalization behind the OCL2Cypher tool
(`../ocl2cypher`). It defines a UML/OCL source language, the snapshot-to-graph
construction, the OCL-to-Cypher compiler, and direct semantics for OCL source
expressions and for a restricted Cypher AST. It proves that the generated Cypher
returns exactly the objects that violate the source invariant.

| Path | Content |
| --- | --- |
| [`isabelle_stage1/`](isabelle_stage1) | The Isabelle session `UML_OCL_Graph_Verification` (16 theories, declared in [`ROOT`](isabelle_stage1/ROOT)) and its [technical notes](isabelle_stage1/README.md) |
| [`usemodel/`](usemodel) | LaTeX sources of the accompanying paper (`main.tex`, `paper.tex`, `formal.tex`) and the USE models used as examples (`ER.use`, `REL.use`, `families.use`, `persons.use`) |

Generated Isabelle heaps, logs and LaTeX outputs are not tracked; they are rebuilt locally.

## 1. Requirements

- **Isabelle2025-2** for Linux, macOS or Windows. The session imports only `HOL`
  (and `HOL.Real`), so no Archive of Formal Proofs entry or other third-party
  component is needed.

## 2. Installing Isabelle

Download the Isabelle2025-2 bundle for your platform from the official site
<https://isabelle.in.tum.de/> (older releases are listed on the site's download pages).

| Platform | Installation | Command-line tool |
| --- | --- | --- |
| Linux | Extract the `.tar.gz` archive, e.g. into `~/opt` | `~/opt/Isabelle2025-2/bin/isabelle` |
| macOS | Open the `.dmg` and copy `Isabelle2025-2.app` to `/Applications` | `/Applications/Isabelle2025-2.app/bin/isabelle` |
| Windows | Run the installer `.exe` | `Isabelle2025-2\bin\isabelle` from the bundled Cygwin terminal (`Isabelle2025-2\Cygwin-Terminal.bat`) |

Put the `bin` directory on your `PATH` (or use the full path below) and check the installation:

```bash
isabelle version          # prints Isabelle2025-2
```

The bundle already contains the prebuilt `HOL` image, so nothing else has to be built first.

## 3. Checking the complete development

From this directory (`use-neo4j/Isabelle-HolIsL`):

```bash
isabelle build -v -d isabelle_stage1 UML_OCL_Graph_Verification
```

The command checks every theory of the session. It succeeds when it exits with
status 0 and the log ends with `Finished UML_OCL_Graph_Verification`; a failing
proof makes the build fail with the theory, line and error. Add `-c` to discard
a previously built heap and check everything again:

```bash
isabelle build -c -v -d isabelle_stage1 UML_OCL_Graph_Verification
```

On Windows, run the same commands in the Cygwin terminal of the Isabelle bundle,
or from PowerShell through its `bash.exe` (adapt both paths to your installation):

```powershell
$env:HOME = '/tmp'
& 'C:\Isabelle2025-2\contrib\cygwin\bin\bash.exe' --login -c `
  "/cygdrive/c/Isabelle2025-2/bin/isabelle build -v -d /cygdrive/c/path/to/use-neo4j/Isabelle-HolIsL/isabelle_stage1 UML_OCL_Graph_Verification"
```

### Checking that no proof is skipped

The development contains no `sorry`, `oops` or `axiomatization`; every result is
proved from the definitions in Isabelle/HOL. This can be confirmed with:

```bash
grep -nE '\bsorry\b|\boops\b|axiomatization' isabelle_stage1/*.thy   # prints nothing
```

The three `value` commands in `Example.thy` are evaluated by Isabelle's built-in
code generator; they need no external compiler.

## 4. Browsing the proofs in Isabelle/jEdit

To check the theories interactively from source (the editor processes all imports first):

```bash
isabelle jedit -d isabelle_stage1 -l HOL isabelle_stage1/OclCypherCorrectness.thy
```

After `isabelle build`, the prebuilt session image opens faster, with all theories already checked:

```bash
isabelle jedit -d isabelle_stage1 -l UML_OCL_Graph_Verification isabelle_stage1/OclCypherCorrectness.thy
```

In jEdit, keep **Continuous checking** enabled, wait until the theory no longer
shows unprocessed (pink) regions, and place the cursor after a `theorem` or its
`qed` to see the statement in the **Output** panel.

## 5. Main results

The end-to-end theorems are in `isabelle_stage1/OclCypherCorrectness.thy`:

| Theorem | Statement |
| --- | --- |
| `ocl_cypher_expr_correct` | For every well-typed OCL expression, evaluating the generated Cypher expression on the generated graph gives the same value as evaluating the OCL expression on the snapshot |
| `ocl_cypher_correct` | For an admissible snapshot and a successfully compiled invariant: the generated graph conforms to the graph metamodel, objects and nodes are in bijection, every object gets the same predicate value on both sides, and the set of IDs returned by the Cypher query equals the set of OCL violations |

They rest on the following intermediate results:

| Result | Theory | Meaning |
| --- | --- | --- |
| `build_graph_conforms` | `Build.thy` | Every admissible model and snapshot is turned into a graph that conforms to `MM_Graph` |
| `compile_rejects_ill_typed_ocl`, `compile_total_on_admitted_invariant` | `Compile.thy` | The compiler rejects ill-typed OCL and succeeds on every admitted invariant |
| `lower_expr_semantic_preservation`, `transformation_correct_pointwise` | `Semantics.thy` | Lowering from Core to the graph-query AST preserves values, under assumptions about graph observations |
| `build_attr/nav/scan_observation_adequate`, `transformation_correct` | `Adequacy.thy` | The generated graph discharges those assumptions; violation sets agree at the query level |
| `resolve_expr_preserves_source_value` | `OclSourceCorrectness.thy` | Name resolution preserves the value of source OCL expressions |
| `realize_expr_preserves_value`, `validation_preserved` | `CypherSemantics.thy` | Realization into the restricted Cypher AST preserves values and violation sets |

## 6. Theory map

The theories are listed in dependency order (as in `ROOT`):

| Theory | Content |
| --- | --- |
| `ClassMetamodel` | Source-side metamodel: classes, attributes, associations, inheritance, snapshots |
| `GraphMetamodel` | Two-level property-graph metamodel `MM_Graph` |
| `Build` | Representation specification `Sigma` and the snapshot-to-graph builder `build` |
| `OCL` | Surface OCL syntax, type inference, `invariant_wf`, the supported fragment `supported_expr` |
| `Core` | Resolved Core AST and the front end from surface OCL |
| `Query` | Representation-aware graph-query AST and lowering from Core |
| `Cypher` | Restricted read-only Cypher AST and `realize_query` |
| `Compile` | Whole compiler `compile_invariant`/`compile_cypher` and its safety lemmas |
| `Semantics` | Semantic values, evaluators for Core and queries, preservation of lowering |
| `OclSourceSemantics` | Direct evaluation `eval_ocl` of the source OCL AST |
| `Adequacy` | Concrete observations over snapshots and generated graphs; `transformation_correct` |
| `OclSourceCorrectness` | Resolution preserves source values; source violation sets |
| `CypherSemantics` | Direct evaluation `eval_cy_expr` of the restricted Cypher AST and its preservation results |
| `OclCypherCorrectness` | End-to-end correctness of OCL source expressions versus generated Cypher |
| `Example` | Executable Branch–Employee example from the paper |
| `OclSourceExamples` | Source regressions with independently stated expected values |

[`isabelle_stage1/README.md`](isabelle_stage1/README.md) explains the compiler stages,
the supported OCL fragment and the USE-aligned semantic profile in detail.

## 7. Relation to the OCL2Cypher implementation

The formalization covers the OCL fragment of `OCL.thy`: literals, `self`, variables,
`let`, `if`, attributes, navigation without qualifiers, `allInstances`, the Boolean
connectives, comparisons, `+ - *`, `div`/`mod`, `size`/`isEmpty`/`notEmpty`/`sum`,
`count`/`includes`/`excludes` and the iterators `select`, `reject`, `collect`,
`forAll`, `exists`. Integers and Reals are mathematical; the Cypher side is a
restricted AST, not query text.

The Java tool in `../ocl2cypher` is a separate, hand-written implementation of the
same rules. It supports further constructs (qualifiers, association classes, type
tests and casts, `isUnique`, set operations and more numeric operations), represents
undefined values with tagged Cypher values, certifies INT64/binary64 ranges, prints
query text and runs it on Neo4j. Those parts are checked by tests and experiments,
not by these proofs; see section 10.5 of the [tool README](../ocl2cypher/README.md#105-phạm-vi-chứng-minh-và-hiện-thực).
