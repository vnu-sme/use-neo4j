theory CypherNull
  imports UML_OCL_Graph_Verification_Independent.IndependentSource
          "HOL-Library.Multiset"
begin

section \<open>A semantics of the read-only Cypher fragment, with null\<close>

text \<open>
  This theory gives the generated queries a semantics of their own, as Cypher
  (Neo4j 5) evaluates them.  It is independent of the OCL semantics:

    * the value domain is Cypher's (null, booleans, integers, floats,
      strings, lists, maps, nodes); there is no OCL "undefined";
    * AND/OR/XOR/NOT are Cypher's three-valued logic over null;
    * comparisons with null give null (null = null is null);
    * a searched CASE skips a WHEN whose condition is null or false and
      returns null when no branch is taken and ELSE is missing;
    * property access on null or on a missing key gives null;
    * a list comprehension and a WHERE keep exactly the rows whose
      predicate is true (null and false are dropped);
    * any()/all() are the three-valued disjunction/conjunction;
    * COLLECT { MATCH ... RETURN [DISTINCT] ... } subqueries enumerate the
      matches of a pattern in the property graph.

  Evaluation returns None for a run-time error (a type error, an integer
  division by zero, an unbound variable).  Constructs that the fragment does
  not model (list/map comparison, float modulo, string conversion, ...) also
  give None.  The correctness theorem tr_correct in TaggedCorrectness proves
  that the generated queries never reach None, so these choices cannot hide
  a case.

  Row order of a subquery is not specified by Cypher.  The evaluator is
  therefore parameterised by an arbitrary enumeration
  \<omega> :: cy_val multiset \<Rightarrow> cy_val list with mset (\<omega> m) = m; all results are
  proved for every such \<omega>.

  Modelling abstractions (stated, not proved): Cypher INTEGER is a 64-bit
  integer and FLOAT is IEEE binary64; here they are int and real.  The Java
  realizer only emits native arithmetic under an integer-range or
  exact-binary64 certificate, which is exactly the situation in which the
  two readings agree.
\<close>

subsection \<open>Values\<close>

datatype cy_val =
    CVNull
  | CVBool bool
  | CVInt int
  | CVFloat real
  | CVStr string
  | CVList "cy_val list"
  | CVMap "(string \<times> cy_val) list"
  | CVNode oid

fun cy_of_pg :: "pg_value \<Rightarrow> cy_val" where
  "cy_of_pg (PGVBoolean b) = CVBool b"
| "cy_of_pg (PGVInteger i) = CVInt i"
| "cy_of_pg (PGVReal r) = CVFloat r"
| "cy_of_pg (PGVString s) = CVStr s"

text \<open>A missing property reads as null.\<close>

definition cy_prop :: "pg_value option \<Rightarrow> cy_val" where
  "cy_prop v = (case v of None \<Rightarrow> CVNull | Some p \<Rightarrow> cy_of_pg p)"

lemma cy_prop_simps[simp]:
  "cy_prop None = CVNull"
  "cy_prop (Some p) = cy_of_pg p"
  by (simp_all add: cy_prop_def)


subsection \<open>Three-valued logic\<close>

definition is_bool3 :: "cy_val \<Rightarrow> bool" where
  "is_bool3 v \<longleftrightarrow> v = CVNull \<or> (\<exists>b. v = CVBool b)"

lemma is_bool3_simps[simp]:
  "is_bool3 CVNull"
  "is_bool3 (CVBool b)"
  "\<not> is_bool3 (CVInt i)"
  "\<not> is_bool3 (CVFloat r)"
  "\<not> is_bool3 (CVStr s)"
  "\<not> is_bool3 (CVList xs)"
  "\<not> is_bool3 (CVMap m)"
  "\<not> is_bool3 (CVNode n)"
  by (simp_all add: is_bool3_def)

fun cy_not :: "cy_val \<Rightarrow> cy_val option" where
  "cy_not CVNull = Some CVNull"
| "cy_not (CVBool b) = Some (CVBool (\<not> b))"
| "cy_not _ = None"

definition cy_and :: "cy_val \<Rightarrow> cy_val \<Rightarrow> cy_val option" where
  "cy_and a b =
     (if is_bool3 a \<and> is_bool3 b then
        Some (if a = CVBool False \<or> b = CVBool False then CVBool False
              else if a = CVNull \<or> b = CVNull then CVNull
              else CVBool True)
      else None)"

definition cy_or :: "cy_val \<Rightarrow> cy_val \<Rightarrow> cy_val option" where
  "cy_or a b =
     (if is_bool3 a \<and> is_bool3 b then
        Some (if a = CVBool True \<or> b = CVBool True then CVBool True
              else if a = CVNull \<or> b = CVNull then CVNull
              else CVBool False)
      else None)"

definition cy_xor :: "cy_val \<Rightarrow> cy_val \<Rightarrow> cy_val option" where
  "cy_xor a b =
     (if is_bool3 a \<and> is_bool3 b then
        Some (case (a, b) of
                (CVBool x, CVBool y) \<Rightarrow> CVBool (x \<noteq> y)
              | _ \<Rightarrow> CVNull)
      else None)"


subsection \<open>Equality and ordering\<close>

text \<open>
  Equality: null on either side gives null; an integer and a float are
  compared numerically; values of different types are not equal.  Equality
  of lists and maps is outside the modelled fragment.
\<close>

fun cy_eq :: "cy_val \<Rightarrow> cy_val \<Rightarrow> cy_val option" where
  "cy_eq CVNull _ = Some CVNull"
| "cy_eq _ CVNull = Some CVNull"
| "cy_eq (CVList _) _ = None"
| "cy_eq _ (CVList _) = None"
| "cy_eq (CVMap _) _ = None"
| "cy_eq _ (CVMap _) = None"
| "cy_eq (CVBool a) (CVBool b) = Some (CVBool (a = b))"
| "cy_eq (CVInt a) (CVInt b) = Some (CVBool (a = b))"
| "cy_eq (CVInt a) (CVFloat b) = Some (CVBool (of_int a = b))"
| "cy_eq (CVFloat a) (CVInt b) = Some (CVBool (a = of_int b))"
| "cy_eq (CVFloat a) (CVFloat b) = Some (CVBool (a = b))"
| "cy_eq (CVStr a) (CVStr b) = Some (CVBool (a = b))"
| "cy_eq (CVNode a) (CVNode b) = Some (CVBool (a = b))"
| "cy_eq _ _ = Some (CVBool False)"

lemma cy_eq_null_right[simp]: "cy_eq v CVNull = Some CVNull"
  by (cases v) simp_all

text \<open>
  Strings are ordered lexicographically by character code (Isabelle's lexord,
  in which a proper prefix is smaller).  This definition is independent of
  the OCL one; lemma cy_str_less_ocl (TaggedCorrectness) proves that they
  coincide.  Characters are Isabelle's 8-bit char, as on the OCL side.
\<close>

definition cy_str_less :: "string \<Rightarrow> string \<Rightarrow> bool" where
  "cy_str_less x y \<longleftrightarrow>
     (map (of_char :: char \<Rightarrow> nat) x, map of_char y) \<in> lexord {(a, b). a < b}"

fun cy_num :: "cy_val \<Rightarrow> real option" where
  "cy_num (CVInt i) = Some (of_int i)"
| "cy_num (CVFloat r) = Some r"
| "cy_num _ = None"

datatype cy_cmp = CLt | CLe | CGt | CGe

fun cmp_real :: "cy_cmp \<Rightarrow> real \<Rightarrow> real \<Rightarrow> bool" where
  "cmp_real CLt x y = (x < y)"
| "cmp_real CLe x y = (x \<le> y)"
| "cmp_real CGt x y = (x > y)"
| "cmp_real CGe x y = (x \<ge> y)"

fun cmp_str :: "cy_cmp \<Rightarrow> string \<Rightarrow> string \<Rightarrow> bool" where
  "cmp_str CLt x y = cy_str_less x y"
| "cmp_str CLe x y = (x = y \<or> cy_str_less x y)"
| "cmp_str CGt x y = cy_str_less y x"
| "cmp_str CGe x y = (x = y \<or> cy_str_less y x)"

fun cmp_bool :: "cy_cmp \<Rightarrow> bool \<Rightarrow> bool \<Rightarrow> bool" where
  "cmp_bool CLt x y = (\<not> x \<and> y)"
| "cmp_bool CLe x y = (x \<longrightarrow> y)"
| "cmp_bool CGt x y = (x \<and> \<not> y)"
| "cmp_bool CGe x y = (y \<longrightarrow> x)"

text \<open>
  Ordering: null on either side gives null, numbers compare numerically,
  strings lexicographically, booleans with false < true; values of
  incomparable scalar types give null.  Ordering lists, maps or nodes is
  outside the modelled fragment.
\<close>

fun cy_order_aux :: "cy_cmp \<Rightarrow> cy_val \<Rightarrow> cy_val \<Rightarrow> cy_val option" where
  "cy_order_aux c (CVStr x) (CVStr y) = Some (CVBool (cmp_str c x y))"
| "cy_order_aux c (CVBool x) (CVBool y) = Some (CVBool (cmp_bool c x y))"
| "cy_order_aux c (CVList _) _ = None"
| "cy_order_aux c _ (CVList _) = None"
| "cy_order_aux c (CVMap _) _ = None"
| "cy_order_aux c _ (CVMap _) = None"
| "cy_order_aux c (CVNode _) _ = None"
| "cy_order_aux c _ (CVNode _) = None"
| "cy_order_aux c _ _ = Some CVNull"

definition cy_order :: "cy_cmp \<Rightarrow> cy_val \<Rightarrow> cy_val \<Rightarrow> cy_val option" where
  "cy_order c a b =
     (if a = CVNull \<or> b = CVNull then Some CVNull
      else case (cy_num a, cy_num b) of
             (Some x, Some y) \<Rightarrow> Some (CVBool (cmp_real c x y))
           | _ \<Rightarrow> cy_order_aux c a b)"


subsection \<open>Arithmetic\<close>

text \<open>
  Integer division truncates toward zero and the remainder takes the sign of
  the dividend (Java semantics, which Neo4j uses).  Both are defined here
  directly; lemmas below relate them to the OCL operations.  An integer
  division or modulo by zero is a run-time error.
\<close>

definition cy_int_div :: "int \<Rightarrow> int \<Rightarrow> int" where
  "cy_int_div a b = sgn a * sgn b * (\<bar>a\<bar> div \<bar>b\<bar>)"

text \<open>The remainder is fixed by the identity (a / b) * b + a % b = a
  (Java Language Specification 15.17.3).\<close>

definition cy_int_mod :: "int \<Rightarrow> int \<Rightarrow> int" where
  "cy_int_mod a b = a - b * cy_int_div a b"

datatype cy_arith = AAdd | ASub | AMul

fun arith_int :: "cy_arith \<Rightarrow> int \<Rightarrow> int \<Rightarrow> int" where
  "arith_int AAdd x y = x + y"
| "arith_int ASub x y = x - y"
| "arith_int AMul x y = x * y"

fun arith_real :: "cy_arith \<Rightarrow> real \<Rightarrow> real \<Rightarrow> real" where
  "arith_real AAdd x y = x + y"
| "arith_real ASub x y = x - y"
| "arith_real AMul x y = x * y"

definition cy_arith :: "cy_arith \<Rightarrow> cy_val \<Rightarrow> cy_val \<Rightarrow> cy_val option" where
  "cy_arith op a b =
     (if a = CVNull \<or> b = CVNull then Some CVNull
      else case (a, b) of
             (CVInt x, CVInt y) \<Rightarrow> Some (CVInt (arith_int op x y))
           | (CVStr x, CVStr y) \<Rightarrow> (if op = AAdd then Some (CVStr (x @ y)) else None)
           | _ \<Rightarrow> (case (cy_num a, cy_num b) of
                     (Some x, Some y) \<Rightarrow> Some (CVFloat (arith_real op x y))
                   | _ \<Rightarrow> None))"

text \<open>Numeric abstraction.  Cypher INTEGER is 64-bit and FLOAT is IEEE-754
  double; here they are HOL int and real (no overflow, no rounding, no NaN or
  infinity).  Neo4j returns Infinity/NaN for float division by zero and raises
  an error for integer division by zero; cy_div gives None (error) in both
  cases.  The supported OCL profile has only Integer div and mod; the tagged
  realization (divGuard, divisor) never divides by zero and never divides
  floats, so neither case is reached by generated code.\<close>

definition cy_div :: "cy_val \<Rightarrow> cy_val \<Rightarrow> cy_val option" where
  "cy_div a b =
     (if a = CVNull \<or> b = CVNull then Some CVNull
      else case (a, b) of
             (CVInt x, CVInt y) \<Rightarrow> (if y = 0 then None else Some (CVInt (cy_int_div x y)))
           | _ \<Rightarrow> (case (cy_num a, cy_num b) of
                     (Some x, Some y) \<Rightarrow> (if y = 0 then None else Some (CVFloat (x / y)))
                   | _ \<Rightarrow> None))"

definition cy_mod :: "cy_val \<Rightarrow> cy_val \<Rightarrow> cy_val option" where
  "cy_mod a b =
     (if a = CVNull \<or> b = CVNull then Some CVNull
      else case (a, b) of
             (CVInt x, CVInt y) \<Rightarrow> (if y = 0 then None else Some (CVInt (cy_int_mod x y)))
           | _ \<Rightarrow> None)"

fun cy_neg :: "cy_val \<Rightarrow> cy_val option" where
  "cy_neg CVNull = Some CVNull"
| "cy_neg (CVInt i) = Some (CVInt (- i))"
| "cy_neg (CVFloat r) = Some (CVFloat (- r))"
| "cy_neg _ = None"


subsection \<open>Binary operators and functions\<close>

datatype cx_binop =
    XOr | XXor | XAnd
  | XEq | XNeq | XLt | XLe | XGt | XGe
  | XAdd | XSub | XMul | XDiv | XMod

primrec cy_binop :: "cx_binop \<Rightarrow> cy_val \<Rightarrow> cy_val \<Rightarrow> cy_val option" where
  "cy_binop XOr a b = cy_or a b"
| "cy_binop XXor a b = cy_xor a b"
| "cy_binop XAnd a b = cy_and a b"
| "cy_binop XEq a b = cy_eq a b"
| "cy_binop XNeq a b = Option.bind (cy_eq a b) cy_not"
| "cy_binop XLt a b = cy_order CLt a b"
| "cy_binop XLe a b = cy_order CLe a b"
| "cy_binop XGt a b = cy_order CGt a b"
| "cy_binop XGe a b = cy_order CGe a b"
| "cy_binop XAdd a b = cy_arith AAdd a b"
| "cy_binop XSub a b = cy_arith ASub a b"
| "cy_binop XMul a b = cy_arith AMul a b"
| "cy_binop XDiv a b = cy_div a b"
| "cy_binop XMod a b = cy_mod a b"

datatype cx_fun = FHead | FSize | FToInteger | FToFloat

fun cy_fun :: "cx_fun \<Rightarrow> cy_val \<Rightarrow> cy_val option" where
  "cy_fun FHead CVNull = Some CVNull"
| "cy_fun FHead (CVList []) = Some CVNull"
| "cy_fun FHead (CVList (x # xs)) = Some x"
| "cy_fun FSize CVNull = Some CVNull"
| "cy_fun FSize (CVList xs) = Some (CVInt (int (length xs)))"
| "cy_fun FSize (CVStr s) = Some (CVInt (int (length s)))"
| "cy_fun FToInteger CVNull = Some CVNull"
| "cy_fun FToInteger (CVInt i) = Some (CVInt i)"
| "cy_fun FToInteger (CVFloat r) =
     Some (CVInt (if 0 \<le> r then \<lfloor>r\<rfloor> else \<lceil>r\<rceil>))"
| "cy_fun FToFloat CVNull = Some CVNull"
| "cy_fun FToFloat (CVInt i) = Some (CVFloat (of_int i))"
| "cy_fun FToFloat (CVFloat r) = Some (CVFloat r)"
| "cy_fun _ _ = None"


subsection \<open>Property access, CASE, comprehension, quantifiers, reduce\<close>

fun cy_get :: "(oid, 'e) property_graph \<Rightarrow> cy_val \<Rightarrow> string \<Rightarrow> cy_val option" where
  "cy_get G CVNull k = Some CVNull"
| "cy_get G (CVMap m) k = Some (case map_of m k of Some v \<Rightarrow> v | None \<Rightarrow> CVNull)"
| "cy_get G (CVNode n) k = Some (cy_prop (pg_node_properties G n k))"
| "cy_get G _ k = None"

text \<open>Searched CASE: the first WHEN whose condition is true selects its
  result; null and false fall through; a non-Boolean condition is an error.
  Only the selected result is observed.\<close>

fun cy_case :: "(cy_val option \<times> cy_val option) list \<Rightarrow> cy_val option \<Rightarrow> cy_val option" where
  "cy_case [] d = d"
| "cy_case ((c, r) # bs) d =
     (case c of
        Some (CVBool True) \<Rightarrow> r
      | Some (CVBool False) \<Rightarrow> cy_case bs d
      | Some CVNull \<Rightarrow> cy_case bs d
      | _ \<Rightarrow> None)"

text \<open>[x IN list WHERE w | p]: an element is kept iff w is true.\<close>

fun cy_comp ::
  "(cy_val \<Rightarrow> cy_val option) \<Rightarrow> (cy_val \<Rightarrow> cy_val option) \<Rightarrow>
   cy_val list \<Rightarrow> cy_val list option" where
  "cy_comp w p [] = Some []"
| "cy_comp w p (v # vs) =
     (case w v of
        Some (CVBool True) \<Rightarrow>
          (case p v of
             None \<Rightarrow> None
           | Some r \<Rightarrow> map_option (Cons r) (cy_comp w p vs))
      | Some (CVBool False) \<Rightarrow> cy_comp w p vs
      | Some CVNull \<Rightarrow> cy_comp w p vs
      | _ \<Rightarrow> None)"

definition cy_preds :: "(cy_val \<Rightarrow> cy_val option) \<Rightarrow> cy_val list \<Rightarrow> cy_val list option" where
  "cy_preds w vs =
     (case those (map w vs) of
        None \<Rightarrow> None
      | Some ps \<Rightarrow> if list_all is_bool3 ps then Some ps else None)"

definition cy_any :: "(cy_val \<Rightarrow> cy_val option) \<Rightarrow> cy_val list \<Rightarrow> cy_val option" where
  "cy_any w vs =
     map_option
       (\<lambda>ps. if CVBool True \<in> set ps then CVBool True
             else if CVNull \<in> set ps then CVNull else CVBool False)
       (cy_preds w vs)"

definition cy_all :: "(cy_val \<Rightarrow> cy_val option) \<Rightarrow> cy_val list \<Rightarrow> cy_val option" where
  "cy_all w vs =
     map_option
       (\<lambda>ps. if CVBool False \<in> set ps then CVBool False
             else if CVNull \<in> set ps then CVNull else CVBool True)
       (cy_preds w vs)"

fun cy_reduce ::
  "(cy_val \<Rightarrow> cy_val \<Rightarrow> cy_val option) \<Rightarrow> cy_val \<Rightarrow> cy_val list \<Rightarrow> cy_val option" where
  "cy_reduce f a [] = Some a"
| "cy_reduce f a (v # vs) = (case f a v of None \<Rightarrow> None | Some a' \<Rightarrow> cy_reduce f a' vs)"


subsection \<open>Pattern matching for COLLECT subqueries\<close>

text \<open>A node pattern (v {k: e}) matches a node whose property k is equal
  (Cypher equality, so null never matches) to the value of e.\<close>

definition node_has ::
  "(oid, 'e) property_graph \<Rightarrow> oid \<Rightarrow> property_key \<Rightarrow> cy_val \<Rightarrow> bool" where
  "node_has G n k v \<longleftrightarrow>
     n \<in> pg_nodes G \<and> cy_eq (cy_prop (pg_node_properties G n k)) v = Some (CVBool True)"

fun hop_near :: "(oid, 'e) property_graph \<Rightarrow> cy_traversal \<Rightarrow> 'e \<Rightarrow> oid" where
  "hop_near G CyOut ed = pg_source G ed"
| "hop_near G CyIn ed = pg_target G ed"

fun hop_far :: "(oid, 'e) property_graph \<Rightarrow> cy_traversal \<Rightarrow> 'e \<Rightarrow> oid" where
  "hop_far G CyOut ed = pg_target G ed"
| "hop_far G CyIn ed = pg_source G ed"

text \<open>The matches of (s {k: e})-[:T]->(t), or (s {k: e})<-[:T]-(t) for CyIn:
  one match per relationship.\<close>

definition hop_edges ::
  "(oid, 'e) property_graph \<Rightarrow> property_key \<Rightarrow> cy_val \<Rightarrow>
   relationship_type \<Rightarrow> cy_traversal \<Rightarrow> 'e set" where
  "hop_edges G k v t d =
     {ed \<in> pg_edges G. pg_edge_type G ed = t \<and> node_has G (hop_near G d ed) k v}"

text \<open>Collecting the RETURN values of all matches.  An error in any row is an
  error of the subquery.  DISTINCT keeps one occurrence per value.  The order
  of the resulting list is chosen by the enumeration \<omega>.\<close>

definition cy_rows ::
  "(cy_val multiset \<Rightarrow> cy_val list) \<Rightarrow> bool \<Rightarrow> cy_val option multiset \<Rightarrow> cy_val option" where
  "cy_rows \<omega> d R =
     (if None \<in># R then None
      else Some (CVList (\<omega> (if d then mset_set (set_mset (image_mset the R))
                             else image_mset the R))))"


subsection \<open>Expressions\<close>

datatype cx_expr =
    XNull
  | XBool bool
  | XInt int
  | XFloat real
  | XStr string
  | XVar vname
  | XList "cx_expr list"
  | XMap "(string \<times> cx_expr) list"
  | XProp cx_expr string
  | XNot cx_expr
  | XNeg cx_expr
  | XIsNull cx_expr
  | XBin cx_binop cx_expr cx_expr
  | XFun cx_fun cx_expr
  | XCase "(cx_expr \<times> cx_expr) list" cx_expr
  | XComp vname cx_expr cx_expr cx_expr
      \<comment> \<open>[x IN list WHERE w | p]\<close>
  | XAny vname cx_expr cx_expr
      \<comment> \<open>any(x IN list WHERE w)\<close>
  | XAll vname cx_expr cx_expr
      \<comment> \<open>all(x IN list WHERE w)\<close>
  | XReduce vname cx_expr vname cx_expr cx_expr
      \<comment> \<open>reduce(acc = init, x IN list | step)\<close>
  | XCollectNodes vname graph_label bool cx_expr
      \<comment> \<open>COLLECT { MATCH (v:L) RETURN [DISTINCT] r }\<close>
  | XCollectKey vname property_key cx_expr cx_expr
      \<comment> \<open>COLLECT { MATCH (v {k: e}) RETURN r }\<close>
  | XCollectHop vname property_key cx_expr relationship_type cy_traversal vname bool cx_expr
      \<comment> \<open>COLLECT { MATCH (s {k: e})-[:T]->(t) RETURN [DISTINCT] r }\<close>

type_synonym cy_env = "(vname \<times> cy_val) list"

primrec cx_eval ::
  "(cy_val multiset \<Rightarrow> cy_val list) \<Rightarrow> (oid, 'e) property_graph \<Rightarrow>
   cy_env \<Rightarrow> cx_expr \<Rightarrow> cy_val option" where
  "cx_eval \<omega> G \<sigma> XNull = Some CVNull"
| "cx_eval \<omega> G \<sigma> (XBool b) = Some (CVBool b)"
| "cx_eval \<omega> G \<sigma> (XInt i) = Some (CVInt i)"
| "cx_eval \<omega> G \<sigma> (XFloat r) = Some (CVFloat r)"
| "cx_eval \<omega> G \<sigma> (XStr s) = Some (CVStr s)"
| "cx_eval \<omega> G \<sigma> (XVar x) = map_of \<sigma> x"
| "cx_eval \<omega> G \<sigma> (XList es) = map_option CVList (those (map (cx_eval \<omega> G \<sigma>) es))"
| "cx_eval \<omega> G \<sigma> (XMap kes) =
     map_option CVMap
       (those (map (\<lambda>(k, v). map_option (Pair k) v)
                   (map (map_prod id (cx_eval \<omega> G \<sigma>)) kes)))"
| "cx_eval \<omega> G \<sigma> (XProp e k) = Option.bind (cx_eval \<omega> G \<sigma> e) (\<lambda>v. cy_get G v k)"
| "cx_eval \<omega> G \<sigma> (XNot e) = Option.bind (cx_eval \<omega> G \<sigma> e) cy_not"
| "cx_eval \<omega> G \<sigma> (XNeg e) = Option.bind (cx_eval \<omega> G \<sigma> e) cy_neg"
| "cx_eval \<omega> G \<sigma> (XIsNull e) = map_option (\<lambda>v. CVBool (v = CVNull)) (cx_eval \<omega> G \<sigma> e)"
| "cx_eval \<omega> G \<sigma> (XBin op a b) =
     (case (cx_eval \<omega> G \<sigma> a, cx_eval \<omega> G \<sigma> b) of
        (Some x, Some y) \<Rightarrow> cy_binop op x y
      | _ \<Rightarrow> None)"
| "cx_eval \<omega> G \<sigma> (XFun f e) = Option.bind (cx_eval \<omega> G \<sigma> e) (cy_fun f)"
| "cx_eval \<omega> G \<sigma> (XCase bs d) =
     cy_case (map (map_prod (cx_eval \<omega> G \<sigma>) (cx_eval \<omega> G \<sigma>)) bs) (cx_eval \<omega> G \<sigma> d)"
| "cx_eval \<omega> G \<sigma> (XComp x l w p) =
     (case cx_eval \<omega> G \<sigma> l of
        Some CVNull \<Rightarrow> Some CVNull
      | Some (CVList vs) \<Rightarrow>
          map_option CVList
            (cy_comp (\<lambda>v. cx_eval \<omega> G ((x, v) # \<sigma>) w)
                     (\<lambda>v. cx_eval \<omega> G ((x, v) # \<sigma>) p) vs)
      | _ \<Rightarrow> None)"
| "cx_eval \<omega> G \<sigma> (XAny x l w) =
     (case cx_eval \<omega> G \<sigma> l of
        Some CVNull \<Rightarrow> Some CVNull
      | Some (CVList vs) \<Rightarrow> cy_any (\<lambda>v. cx_eval \<omega> G ((x, v) # \<sigma>) w) vs
      | _ \<Rightarrow> None)"
| "cx_eval \<omega> G \<sigma> (XAll x l w) =
     (case cx_eval \<omega> G \<sigma> l of
        Some CVNull \<Rightarrow> Some CVNull
      | Some (CVList vs) \<Rightarrow> cy_all (\<lambda>v. cx_eval \<omega> G ((x, v) # \<sigma>) w) vs
      | _ \<Rightarrow> None)"
| "cx_eval \<omega> G \<sigma> (XReduce a i x l s) =
     (case (cx_eval \<omega> G \<sigma> i, cx_eval \<omega> G \<sigma> l) of
        (Some _, Some CVNull) \<Rightarrow> Some CVNull
      | (Some a0, Some (CVList vs)) \<Rightarrow>
          cy_reduce (\<lambda>acc v. cx_eval \<omega> G ((x, v) # (a, acc) # \<sigma>) s) a0 vs
      | _ \<Rightarrow> None)"
| "cx_eval \<omega> G \<sigma> (XCollectNodes v l d r) =
     cy_rows \<omega> d
       (image_mset (\<lambda>n. cx_eval \<omega> G ((v, CVNode n) # \<sigma>) r)
          (mset_set {n \<in> pg_nodes G. l \<in> pg_node_labels G n}))"
| "cx_eval \<omega> G \<sigma> (XCollectKey v k e r) =
     (case cx_eval \<omega> G \<sigma> e of
        None \<Rightarrow> None
      | Some kv \<Rightarrow>
          cy_rows \<omega> False
            (image_mset (\<lambda>n. cx_eval \<omega> G ((v, CVNode n) # \<sigma>) r)
               (mset_set {n. node_has G n k kv})))"
| "cx_eval \<omega> G \<sigma> (XCollectHop s k e t d u dist r) =
     (case cx_eval \<omega> G \<sigma> e of
        None \<Rightarrow> None
      | Some kv \<Rightarrow>
          cy_rows \<omega> dist
            (image_mset
               (\<lambda>ed. cx_eval \<omega> G ((u, CVNode (hop_far G d ed)) #
                                   (s, CVNode (hop_near G d ed)) # \<sigma>) r)
               (mset_set (hop_edges G k kv t d))))"


subsection \<open>The query shape of a validation query\<close>

text \<open>
  MATCH (n:L) WITH n, body AS b WHERE w RETURN DISTINCT r.
  A row is returned iff its WHERE condition is true; null and false drop the
  row; an error in any row is an error of the query.  The result is the set
  of returned values (RETURN DISTINCT; row order is not observed).
\<close>

record cx_query =
  xq_node   :: vname
  xq_label  :: graph_label
  xq_with   :: vname
  xq_body   :: cx_expr
  xq_where  :: cx_expr
  xq_return :: cx_expr

definition cx_row ::
  "(cy_val multiset \<Rightarrow> cy_val list) \<Rightarrow> (oid, 'e) property_graph \<Rightarrow>
   cx_query \<Rightarrow> oid \<Rightarrow> cy_val option option" where
  "cx_row \<omega> G q n =
     (case cx_eval \<omega> G [(xq_node q, CVNode n)] (xq_body q) of
        None \<Rightarrow> None
      | Some b \<Rightarrow>
          (let \<sigma> = [(xq_with q, b), (xq_node q, CVNode n)] in
           case cx_eval \<omega> G \<sigma> (xq_where q) of
             Some (CVBool True) \<Rightarrow> map_option Some (cx_eval \<omega> G \<sigma> (xq_return q))
           | Some (CVBool False) \<Rightarrow> Some None
           | Some CVNull \<Rightarrow> Some None
           | _ \<Rightarrow> None))"

definition cx_scan :: "(oid, 'e) property_graph \<Rightarrow> graph_label \<Rightarrow> oid set" where
  "cx_scan G l = {n \<in> pg_nodes G. l \<in> pg_node_labels G n}"

definition cx_run ::
  "(cy_val multiset \<Rightarrow> cy_val list) \<Rightarrow> (oid, 'e) property_graph \<Rightarrow>
   cx_query \<Rightarrow> cy_val set option" where
  "cx_run \<omega> G q =
     (if \<exists>n\<in>cx_scan G (xq_label q). cx_row \<omega> G q n = None then None
      else Some {r. \<exists>n\<in>cx_scan G (xq_label q). cx_row \<omega> G q n = Some (Some r)})"


subsection \<open>Characteristic Cypher behaviour (sanity checks)\<close>

lemma cypher_null_equality:
  "cx_eval \<omega> G \<sigma> (XBin XEq XNull XNull) = Some CVNull"
  "cx_eval \<omega> G \<sigma> (XBin XNeq XNull (XInt 1)) = Some CVNull"
  "cx_eval \<omega> G \<sigma> (XBin XEq (XInt 1) (XFloat 1)) = Some (CVBool True)"
  "cx_eval \<omega> G \<sigma> (XBin XEq (XInt 1) (XStr ''1'')) = Some (CVBool False)"
  by simp_all

lemma cypher_kleene_logic:
  "cx_eval \<omega> G \<sigma> (XBin XAnd XNull (XBool False)) = Some (CVBool False)"
  "cx_eval \<omega> G \<sigma> (XBin XAnd XNull (XBool True)) = Some CVNull"
  "cx_eval \<omega> G \<sigma> (XBin XOr XNull (XBool True)) = Some (CVBool True)"
  "cx_eval \<omega> G \<sigma> (XBin XOr XNull (XBool False)) = Some CVNull"
  "cx_eval \<omega> G \<sigma> (XNot XNull) = Some CVNull"
  "cx_eval \<omega> G \<sigma> (XBin XAnd (XInt 1) (XBool True)) = None"
  by (simp_all add: cy_and_def cy_or_def)

lemma cypher_case_null_falls_through:
  "cx_eval \<omega> G \<sigma> (XCase [(XNull, XInt 1)] (XInt 2)) = Some (CVInt 2)"
  "cx_eval \<omega> G \<sigma> (XCase [(XBin XEq XNull XNull, XInt 1)] (XInt 2)) = Some (CVInt 2)"
  by simp_all

lemma cypher_property_of_null_and_missing_key:
  "cx_eval \<omega> G \<sigma> (XProp XNull ''k'') = Some CVNull"
  "cx_eval \<omega> G \<sigma> (XProp (XMap [(''a'', XInt 1)]) ''k'') = Some CVNull"
  "cx_eval \<omega> G \<sigma> (XProp (XInt 1) ''k'') = None"
  by simp_all

lemma cypher_comprehension_drops_null:
  "cx_eval \<omega> G \<sigma>
     (XComp ''x'' (XList [XBool True, XNull, XBool False]) (XVar ''x'') (XInt 1)) =
   Some (CVList [CVInt 1])"
  by simp

lemma cypher_quantifiers_three_valued:
  "cx_eval \<omega> G \<sigma> (XAny ''x'' (XList [XNull, XBool False]) (XVar ''x'')) = Some CVNull"
  "cx_eval \<omega> G \<sigma> (XAll ''x'' (XList [XNull, XBool True]) (XVar ''x'')) = Some CVNull"
  "cx_eval \<omega> G \<sigma> (XAll ''x'' (XList [XNull, XBool False]) (XVar ''x'')) = Some (CVBool False)"
  "cx_eval \<omega> G \<sigma> (XAny ''x'' (XList []) (XVar ''x'')) = Some (CVBool False)"
  by (simp_all add: cy_any_def cy_all_def cy_preds_def)

lemma cypher_integer_division:
  "cx_eval \<omega> G \<sigma> (XBin XDiv (XInt (-7)) (XInt 2)) = Some (CVInt (-3))"
  "cx_eval \<omega> G \<sigma> (XBin XMod (XInt (-7)) (XInt 2)) = Some (CVInt (-1))"
  "cx_eval \<omega> G \<sigma> (XBin XDiv (XInt 1) (XInt 0)) = None"
  "cx_eval \<omega> G \<sigma> (XBin XDiv XNull (XInt 0)) = Some CVNull"
  by (simp_all add: cy_div_def cy_mod_def cy_int_div_def cy_int_mod_def)

end
