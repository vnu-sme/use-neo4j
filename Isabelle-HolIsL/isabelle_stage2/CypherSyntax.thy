theory CypherSyntax
  imports OCL_Cypher_Foundations.PropertyGraph
begin

section \<open>Abstract syntax of a read-only Cypher core\<close>

text \<open>
  The fragment follows openCypher 9 / Neo4j 5 and the formal core of
  Francis et al., "Cypher: An Evolving Query Language for Property Graphs"
  (SIGMOD 2018), restricted to read-only queries:

    query   ::= clause* RETURN [DISTINCT] item, ...
    clause  ::= [OPTIONAL] MATCH pattern, ... [WHERE expr]
              | WITH [DISTINCT] item, ... [WHERE expr]
              | UNWIND expr AS x
    item    ::= expr AS x | count([DISTINCT] expr) AS x
              | collect([DISTINCT] expr) AS x | count( * ) AS x
    pattern ::= (x:L1:L2...) ( -[y:T1|T2...]-> (x':...) | <-[...]- (...) )*

  Expressions cover literals, variables, property access, label
  predicates, list literals, the three-valued Boolean operators,
  comparison, arithmetic (including list and string concatenation),
  \<open>IN\<close>, \<open>IS [NOT] NULL\<close>, the functions \<open>size\<close>, \<open>head\<close>, \<open>coalesce\<close>,
  \<open>toFloat\<close>, searched \<open>CASE\<close>, list comprehension, the quantifiers
  \<open>all\<close>/\<open>any\<close>/\<open>none\<close>, \<open>reduce\<close> and pattern comprehension.

  Not in the fragment: writes, ORDER BY/SKIP/LIMIT, UNION, CALL and
  subqueries (EXISTS/COUNT/COLLECT), paths and variable-length or
  undirected relationship patterns, map values, parameters.  Inline
  property maps in patterns, \<open>(n {k: e})\<close>, are written as \<open>WHERE n.k = e\<close>,
  which is their definition in openCypher.
\<close>

datatype cval =
    CNull
  | CBool bool
  | CInt int
  | CFloat real
  | CStr string
  | CList "cval list"
  | CNode nat
  | CRel nat

datatype lit = LNull | LBool bool | LInt int | LFloat real | LStr string

datatype cbinop =
    XAnd | XOr | XXor
  | XEq | XNeq | XLt | XLe | XGt | XGe
  | XAdd | XSub | XMul | XDiv | XMod
  | XIn

datatype cfun = FSize | FHead | FCoalesce | FToFloat

datatype quant = QAll | QAny | QNone

datatype dir = DOut | DIn    \<comment> \<open>\<open>-[]->\<close> and \<open>&lt;-[]-\<close>\<close>

datatype npat = NPat "vname option" "label list"
datatype rpat = RPat "vname option" "reltype list" dir
datatype ppat = PPat npat "(rpat \<times> npat) list"

datatype cexpr =
    ELit lit
  | EVar vname
  | EProp cexpr pkey                                  \<comment> \<open>\<open>e.k\<close>\<close>
  | EHasLabel cexpr label                             \<comment> \<open>\<open>e:L\<close>\<close>
  | EList "cexpr list"                                \<comment> \<open>\<open>[e1, ..., en]\<close>\<close>
  | ENot cexpr
  | ENeg cexpr
  | EIsNull cexpr
  | EIsNotNull cexpr
  | EBin cbinop cexpr cexpr
  | EFun cfun "cexpr list"
  | ECase "(cexpr \<times> cexpr) list" "cexpr option"      \<comment> \<open>\<open>CASE WHEN c THEN r ... [ELSE d] END\<close>\<close>
  | EListComp vname cexpr "cexpr option" "cexpr option" \<comment> \<open>\<open>[x IN l WHERE w | p]\<close>\<close>
  | EQuant quant vname cexpr cexpr                    \<comment> \<open>\<open>all(x IN l WHERE w)\<close>\<close>
  | EReduce vname cexpr vname cexpr cexpr             \<comment> \<open>\<open>reduce(a = i, x IN l | e)\<close>\<close>
  | EPatComp ppat "cexpr option" cexpr                \<comment> \<open>\<open>[pattern WHERE w | e]\<close>\<close>

datatype agg = ACount | ACollect

datatype item =
    IExpr cexpr vname          \<comment> \<open>\<open>e AS x\<close> (a grouping key when aggregates are present)\<close>
  | IAgg agg bool cexpr vname  \<comment> \<open>\<open>count([DISTINCT] e) AS x\<close>, \<open>collect([DISTINCT] e) AS x\<close>\<close>
  | ICountStar vname          \<comment> \<open>\<open>count( * ) AS x\<close>\<close>

datatype clause =
    CMatch bool "ppat list" "cexpr option"   \<comment> \<open>\<open>[OPTIONAL] MATCH p1, ..., pn [WHERE w]\<close>\<close>
  | CWith bool "item list" "cexpr option"    \<comment> \<open>\<open>WITH [DISTINCT] items [WHERE w]\<close>\<close>
  | CUnwind cexpr vname                     \<comment> \<open>\<open>UNWIND e AS x\<close>\<close>

datatype query = Query "clause list" bool "item list"   \<comment> \<open>\<open>... RETURN [DISTINCT] items\<close>\<close>

subsection \<open>Variables of patterns\<close>

fun npat_var :: "npat \<Rightarrow> vname option" where "npat_var (NPat v _) = v"
fun rpat_var :: "rpat \<Rightarrow> vname option" where "rpat_var (RPat v _ _) = v"

definition opt_set :: "'a option \<Rightarrow> 'a set" where
  "opt_set v = (case v of None \<Rightarrow> {} | Some x \<Rightarrow> {x})"

fun ppat_vars :: "ppat \<Rightarrow> vname set" where
  "ppat_vars (PPat n hs) =
     opt_set (npat_var n) \<union> (\<Union>(r, m)\<in>set hs. opt_set (rpat_var r) \<union> opt_set (npat_var m))"

text \<open>Convenient constructors.\<close>

abbreviation ETrue :: cexpr where "ETrue \<equiv> ELit (LBool True)"
abbreviation EFalse :: cexpr where "EFalse \<equiv> ELit (LBool False)"
abbreviation ENullE :: cexpr where "ENullE \<equiv> ELit LNull"

end
