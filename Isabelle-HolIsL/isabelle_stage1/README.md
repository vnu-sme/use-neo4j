# Technical notes: OCL validation, compilation and correctness

This note describes the session `UML_OCL_Graph_Verification` in this directory.
Installation, the build command and the theory map are in the
[parent README](../README.md).

## Architecture

```text
MM_Class
   ^
   | model_conforms
   M = classes + attrs + associations + inheritance + OCL invariants
   |
   | OCL validation / resolution against M
   v
Surface OCL AST
   |
   | Front M
   v
Resolved Core AST
   |
   | lower Sigma
   v
Graph Query AST Q
```

The graph branch remains:

```text
(M,S,Sigma) --build--> G
```

The query branch is now:

```text
(M,O_i,Sigma) --compile_invariant--> q_i
```

## Why there are two OCL layers

`ocl_expr` is the surface language. It contains names such as:

- `age`
- `employee`
- `Person`
- iterator variables such as `e`

Those names are not trusted.

`infer_type M C Gamma e` checks every occurrence against the actual model M.
It returns `None` for an invalid OCL expression.

`front M I` runs only for a valid Boolean invariant and resolves names to model keys:

- `self.age` -> resolved attribute key `(ownerClass, age)`
- `self.employee` -> resolved association key + logical navigation direction + target multiplicity
- `Person.allInstances()` -> resolved class key

The later lowering stage therefore never performs ambiguous name lookup.

## Important acceptance condition

```isabelle
invariant_wf M I
```

requires:

```text
I is declared in M
context class exists in M
body type-checks to Boolean
all variables are in scope
attribute access resolves uniquely
association-role navigation resolves uniquely
operators receive legal operand types
iterator source is a collection
iterator body has the required type
expression satisfies the published supported profile
```

`supported_expr M C Gamma e` is the single profile predicate used by the
compiler claims. It admits mathematical Real values, including mixed
Integer/Real arithmetic and comparisons, and String ordering (`<`, `<=`, `>`,
`>=` on two String operands, lexicographic on character codes via
`ocl_str_less`/`sem_compare`; HOL `char` is 8-bit). `sum` is admitted only for Set(Integer) and Bag(Integer); the collection
semantic value does not retain an element type for an empty Real collection.
The surface AST also includes `xor`, `reject`, Integer `div`/`mod`, and
`count`/`includes`/`excludes`. `isUnique` and surface `null`/`invalid` literals
remain outside this AST. These extensions describe the current formalization;
they do not extend the paper's published fragment automatically.

## USE core semantic profile

The value operations, navigation interface and snapshot representation are
aligned with the `USE-OCL2CYPHER-2026-11` profile in `Isabelle-HolIsL`.
USE here means the Java USE core OCL evaluator. This session defines a formal
profile for comparison with that evaluator; it does not prove the USE Java
implementation equivalent to the formal semantics.

| Observation | Formal profile |
|---|---|
| Defined-source `exists` | True exactly when some body evaluation is True |
| Defined-source `forAll` | True exactly when every body evaluation is True |
| Undefined iterator predicate | Does not count as True; `select` drops it, `reject` keeps it |
| Undefined whole iterator source | Remains `SUndefined` before the fold |
| Invariant violation | Any result other than `SBool True` |
| Set enumeration | Distinct values; size equals the cardinality of its support |
| Bag navigation | One occurrence per matching link, retaining repeated endpoints |
| Collection equality | Equal occurrence counts, independent of enumeration order |
| Integer `div`/`mod` | Quotient truncates toward zero; zero divisor yields undefined |
| `count` on an undefined collection | 0 |
| `includes`/`excludes` on an undefined collection | Both False |

Association ends carry `end_unique`; navigation references also carry target
uniqueness and ordering. Multi-valued navigation resolves to Set for unique
ends and Bag for non-unique ends. Ordered navigation is rejected by the
supported-expression predicate. Links carry `link_id`, and snapshot conformance
checks link-ID uniqueness and the constraints imposed by unique ends.
Existing record literals therefore need explicit values for these new fields.

Integers and Reals remain mathematical domains. Comparisons with USE must
stay within the selected runtime's numeric range (USE 7.1.1 Integer is a
32-bit Java `int` that wraps on overflow; Neo4j integers are 64-bit); the formal arithmetic
theorems do not establish machine-overflow behavior. The Cypher text backend,
the parser pipeline and the tagged-value representation belong to the Java
tool in `../../ocl2cypher` and are checked there by tests, not by these proofs.

The full model is accepted by:

```isabelle
ocl_model_conforms M
```

which combines structural class-model conformance with validity of every OCL
invariant. The compiler itself does not require it (admission is per
invariant, see below); only the whole-model totality lemmas
(`compile_total_on_admitted_invariant`, `admitted_model_generates_*`) assume it.

## Compiler

```isabelle
compile_invariant ::
  rep_spec => ocl_model => ocl_invariant => graph_query option
```

A successful result is an actually generated query AST. `None` is rejection.

The compiler additionally requires the same representation contract `Sigma` used by the snapshot builder and requires `builder_supported_model M`, so it cannot compile an OCL query for source data that the graph builder does not represent.

Admission is per invariant: `compiler_admissible Sigma M` is
`model_conforms MM_Class M`, `rep_spec_wf Sigma M` and
`builder_supported_model M`, while the selected invariant must satisfy
`invariant_wf M I` (checked by `front`). An unsupported invariant elsewhere in
`M` does not block compilation of a supported one; see
`compile_total_on_wf_invariant` and `compile_succeeds_iff` in `Compile.thy`.

## Direct source and Cypher evaluation

`OclSourceSemantics.thy` defines `eval_ocl` by recursion over `ocl_expr`.
Its arguments include the source model, context class, type and value
environments, and observations for attributes, navigation and class extents.
`CypherSemantics.thy` defines `eval_cy_expr` by recursion over `cy_expr`,
using graph observations. Both evaluators return `sem_value` and share the
USE-profile value operations above. Source navigation observations now take
`collection_kind` explicitly. Boolean connectives retain their undefined
rules; iterator predicate completion is a separate operation.

`OclSourceCorrectness.thy` contains the source-to-Core correspondence proofs
and the definition of direct source violation sets on snapshots.

The correspondence results connect these evaluators to the compiler stages:

- `resolve_expr_preserves_source_value` relates direct OCL evaluation to
  `eval_core` for well-typed source expressions.
- `realize_expr_preserves_value` relates direct Cypher AST evaluation to
  `eval_query`.
- `validation_preserved` establishes equality of
  direct source and target violation sets under the `adequate_observations`
  assumptions, successful compilation and equal source/graph context
  identifier sets, as used by the existing identifier-preserving builder.

The former name `compile_cypher_preserves_direct_violations` remains an alias
for compatibility. The shorter name changes no assumptions or conclusions.

`ocl_source_violations` and `cypher_violations` provide the corresponding
set-level observations. The concrete graph results in `CypherSemantics.thy`
also cover context selection and projection of the generated stable ID property.
`OclSourceExamples.thy` checks variable shadowing, undefined predicates and
whole sources, empty collections, attribute lookup and navigation cardinality.
`Example.thy` includes two distinct links to the same target: Bag navigation
has size two while the corresponding Set observation has size one.
These definitions cover the formalized OCL and restricted Cypher ASTs;
they do not evaluate arbitrary Cypher text or invoke Neo4j.

## Main safety lemmas

```isabelle
compile_success_model_conforms
compile_success_rep_spec_wf
compile_success_invariant_wf
compile_rejects_ill_typed_ocl
compile_success_has_boolean_source_body
compile_success_has_supported_source_body
compile_total_on_admitted_invariant
admitted_model_generates_query_for_each_invariant
build_graph_conforms
lower_expr_semantic_preservation
compile_invariant_preserves_violations
transformation_correct_pointwise
build_attr_observation_adequate
build_nav_observation_adequate
build_scan_observation_adequate
build_label_iff_subclass
build_class_scan_exact
snapshot_scan_ids_exact
transformation_correct
resolve_expr_preserves_source_value
realize_expr_preserves_value
validation_preserved
ocl_cypher_expr_correct
ocl_cypher_correct
```

Thus successful compilation implies that the source OCL was valid with respect
to M.  Independently, `build_graph_conforms` proves that every admissible
`(Sigma,M,S)` is transformed into a finite graph conforming to `MM_Graph`;
this includes well-formed labels/properties, supported property values, valid
relationship types, and endpoints that exist in the generated node set.

## Core -> Query rules

Examples:

```text
CAttr(e, attribute-key)
  -> QProperty(lower(e), Sigma_attr(attribute-key))

CNavOne(e,r)
  -> QNavOne(lower(e), relationship type + physical traversal from Sigma)

CNavMany(e,r)
  -> QNavMany(lower(e), relationship type + physical traversal from Sigma)

CForAll(C,x,b)
  -> QForAll3(lower(C),x,lower(b))

CExists(C,x,b)
  -> QExists3(lower(C),x,lower(b))

CScan(K)
  -> QScan(Sigma_class_label(K))
```

The logical UML navigation direction is combined with the physical graph direction selected by `Sigma` through `physical_traversal`.

## Final restricted Cypher AST

`Cypher.thy` defines the restricted Cypher AST and `realize_query`;
`Compile.thy` composes the whole compiler into the final formal target artifact:

```isabelle
compile_cypher ::
  rep_spec => ocl_model => ocl_invariant => cypher_query option
```

The produced query contains:

- context label for the initial context scan;
- resolved graph predicate;
- the physical relationship traversal decisions already fixed by `Sigma`;
- `cy_keep_non_true = True`, i.e. violations are all results different from True;
- stable-ID return property;
- `cy_return_distinct = True`.

Thus the complete formal generation chain is now:

```text
OCL surface
   -> infer_type / validation against M
   -> Front (resolved Core)
   -> lower Sigma (Q)
   -> realize_query (restricted Cypher AST)
```

Concrete string serialization is a pure target-syntax step; it is implemented
by the Java tool and checked by tests and by the Neo4j Cypher parser.

## Executable Branch--Employee case study

`Example.thy` instantiates the paper's salary invariant and proves that:

- the class model, invariant, representation specification, and snapshot conform;
- the builder input is admissible and the generated graph conforms to `MM_Graph`;
- source objects and generated nodes are in bijection;
- the physically reversed `EMPLOYEE` relationship is traversed in the correct
  logical direction;
- compilation succeeds and produces a distinct violation query over label
  `Branch`, returning the stable property `id`.

Its executable checks evaluate to:

```text
{"oneBranch", "Alice", "Bob"}
("Bob", "oneBranch")
TraverseIn
```

Run the complete session from the parent directory (`Isabelle-HolIsL`) with:

```bash
isabelle build -v -d isabelle_stage1 UML_OCL_Graph_Verification
```

The strengthened results live in the child session
`UML_OCL_Graph_Verification_Independent` (directory `independent/`):

```bash
isabelle build -v -d isabelle_stage1 UML_OCL_Graph_Verification_Independent
```

`independent/IndependentSource.thy` defines a source semantics that reads the
snapshot directly (slot values, link endpoints, subclass-closed instances; no
`Sigma`, no `build`), proves the bridge lemmas (attribute rule R3
`build_attribute_property_is_slot_value` and `snapshot_attr_observation_native`,
which use injectivity of the property-key map and the id-key condition;
`snapshot_nav_observation_native`, which uses injectivity of the
relationship-type map; `snapshot_scan_observation_native`, which uses
injectivity of the class-label map), plus the congruence lemma
`eval_ocl_observation_congruence`, and proves
`ocl_cypher_correct_independent` and `transformation_correct_independent`.
`independent/IndependentExample.thy` computes the violation set of the example
invariant directly from the snapshot (`{''oneBranch''}`) and shows the
compiled Cypher AST returns exactly that set.

Open the example interactively with:

```bash
isabelle jedit -d isabelle_stage1 -l HOL isabelle_stage1/Example.thy
```

## Semantic preservation

`Semantics.thy` now supplies independent executable evaluators for resolved OCL
Core and the graph-query AST, including undefined values, attributes,
navigation, class scans, Boolean/integer operations, and collection iterators.
It proves by structural induction that lowering preserves every expression and
therefore preserves both the complete violation set and pointwise violation
membership.

The intermediate theorem is deliberately stated in locale
`adequate_observations`. Its three assumptions say that snapshot-to-graph
construction preserves attribute lookup, association navigation, and class
extents. This avoids defining graph evaluation in terms of source evaluation.

`Adequacy.thy` discharges all three assumptions directly from the equations of
`build Sigma M S`. `build_class_scan_exact` additionally proves that scanning
a generated class label selects exactly the snapshot objects of that class
or one of its subclasses; its source-side set uses `subclass_of` directly,
independently of `build_labels`.

Its final theorem `transformation_correct` combines:

- conformance of the generated graph to `MM_Graph`;
- the bijection `obj_id` from source objects to generated nodes;
- successful OCL-to-query compilation; and
- exact equality of the source and target violation sets.

`transformation_correct` is stated at the level of the graph-query AST. The
end-to-end statement over source OCL and the restricted Cypher AST is given in
`OclCypherCorrectness.thy` (next section). Concrete serialization and execution
against an external Neo4j server remain implementation/integration work, not
missing obligations of these theorems.

## End-to-end OCL-to-Cypher correctness

`OclCypherCorrectness.thy` composes the source-side result
`resolve_expr_preserves_source_value` with the Cypher-side result
`realize_expr_preserves_value` and the query-level theorem
`transformation_correct`, over the concrete observations of `Adequacy.thy`:

- `ocl_cypher_expr_correct`: for every expression with
  `infer_type M C Gamma e = Some t`, `eval_cy_expr` on the graph `build Sigma M S`
  of the generated expression `compile_ocl_expr Sigma M C Gamma e` equals
  `eval_ocl` of `e` on the snapshot `S`.
- `ocl_cypher_correct`: if `build_admissible Sigma M S` and
  `compile_cypher Sigma M I = Some cq`, then the generated graph conforms to
  `MM_Graph`, `obj_id` is a bijection from snapshot objects to graph nodes,
  the query predicate is the compiled invariant body, every object obtains the
  same predicate value on both sides, and both `cypher_violations` and
  `cypher_result_ids` of `cq` equal `snapshot_ocl_violations Sigma M S I`.

These are the theorems cited as the final correctness result of the tool.

## Cypher semantics with null (child session `UML_OCL_Graph_Verification_Cypher`)

`eval_cy_expr` above evaluates the restricted Cypher AST over the OCL value
domain. The child session in `cypher/` adds a separate Cypher semantics
(`CypherNull.thy`, evaluator `cx_eval`, query runner `cx_run`) with `null`,
three-valued logic and the other Cypher rules. It formalizes the tagged encoding
generated by the Java realizer (`TaggedRealization.thy`, function `tr`) and
proves:

- `tr_correct` (`TaggedCorrectness.thy`, built on `TaggedValues`, `TaggedOperators`, `TaggedGraph`): for every expression accepted by
  `infer_type`, `supported_expr` and `cy_profile`, and every environment
  related by `Rv`, `cx_eval` of `tr … e` succeeds. Its result is related by
  `Rv T` to `eval_ocl` of `e` over the graph observations.
- `query_correct`: the tagged validation query returns exactly the ids of the
  scanned nodes whose OCL value is not `true`.
- `tagged_cypher_correct` (`TaggedEndToEnd.thy`): on `build Sigma M S` with
  `build_admissible Sigma M S`, the query compiled by `tagged_compile` returns
  `CVStr ` native_ocl_violations M S I`.

Deviations from the Java text (J1–J5) and the numeric abstraction are listed in
the header of `cypher/TaggedRealization.thy` and next to `cy_div` in
`cypher/CypherNull.thy`. `cypher/JavaRules.thy` proves that the former Java rules
for J1 and J2 changed the verdict. Both are now fixed in the Java realizer. See also section 8 of [`../README.md`](../README.md).

