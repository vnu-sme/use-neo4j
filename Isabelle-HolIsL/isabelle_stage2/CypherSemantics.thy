theory CypherSemantics
  imports CypherSyntax
begin

section \<open>Semantics of the Cypher core\<close>

text \<open>
  The semantics is that of Cypher, not of OCL: it has its own value domain
  with \<open>null\<close>, Kleene logic, null-propagating comparison and arithmetic,
  and the clause semantics of Francis et al.: a clause maps a table, i.e. a
  bag (multiset) of records, to a table.

  Outcomes.  \<open>None\<close> stands for every outcome about which the semantics
  makes no claim: a run-time error (type error, integer division by zero,
  integer overflow, unbound variable), a query that Neo4j rejects before
  running it (\<open>query_wf\<close>), and the situations that the fragment leaves
  unspecified (comparing lists or nodes with \<open><\<close>, a result that is not a
  representable number, a pattern comprehension whose pattern refers to a
  variable bound to \<open>null\<close>, grouping values that differ but could be
  equivalent).  The design principle is that a value \<open>Some v\<close> is only
  returned where Cypher (Neo4j 5) returns \<open>v\<close>.

  Numbers.  The semantics is parameterised by a numeric domain: the exact
  domain (all integers and reals) and the Neo4j domain (64-bit integers,
  finite doubles), see \<open>exact_dom\<close> and \<open>neo4j_dom\<close> below.

  Strings.  A string is a list of Isabelle characters (8 bits); it stands
  for the Neo4j string with the same Latin-1 code points, on which length
  and lexicographic order agree.

  Order and nondeterminism.  Rows of a table have no order.  Where
  Cypher turns a bag into a list (\<open>collect\<close>, pattern comprehension) the
  order is unspecified, and Neo4j may choose a different order at every
  use, even for two identical rows.  The semantics is therefore
  nondeterministic: an expression, a clause and a query denote the
  \<^emph>\<open>set\<close> of their possible outcomes (\<open>'a outcomes = 'a option set\<close>), and
  every bag-to-list conversion contributes every permutation.  Bag
  operations choose an outcome independently for every element of the bag
  (\<open>choices\<close>).  The sets are never empty (\<open>ceval_in_ne\<close>, \<open>run_query_in_ne\<close>).

  Graphs.  The semantics is meant for well-formed graphs (\<open>pgraph_wf\<close>:
  no node or relationship listed twice), which every Neo4j graph is.
\<close>

type_synonym crecord = "vname \<Rightarrow> cval option"
type_synonym table = "crecord multiset"
type_synonym 'a outcomes = "'a option set"

subsection \<open>Outcome sets\<close>

text \<open>Sequential composition: an error stops the computation.\<close>

definition bindS :: "'a outcomes \<Rightarrow> ('a \<Rightarrow> 'b outcomes) \<Rightarrow> 'b outcomes" where
  "bindS A f = (\<Union>u\<in>A. case u of None \<Rightarrow> {None} | Some x \<Rightarrow> f x)"

text \<open>Independent choices for the members of a list.\<close>

definition seqS :: "'a set list \<Rightarrow> 'a list set" where
  "seqS As = {xs. list_all2 (\<in>) xs As}"

text \<open>All enumerations of a bag.\<close>

definition perms :: "'a multiset \<Rightarrow> 'a list set" where
  "perms m = {xs. mset xs = m}"

text \<open>Independent choices for the elements of a bag, one per occurrence.\<close>

definition choices :: "('a \<Rightarrow> 'b set) \<Rightarrow> 'a multiset \<Rightarrow> ('a \<times> 'b) multiset set" where
  "choices f A = {Z. image_mset fst Z = A \<and> (\<forall>z\<in>#Z. snd z \<in> f (fst z))}"

definition all_some :: "('a \<times> 'b option) multiset \<Rightarrow> bool" where
  "all_some Z \<longleftrightarrow> (\<forall>z\<in>#Z. snd z \<noteq> None)"

definition mmapS :: "('a \<Rightarrow> 'b outcomes) \<Rightarrow> 'a multiset \<Rightarrow> 'b multiset outcomes" where
  "mmapS f A = (\<lambda>Z. if all_some Z then Some (image_mset (the \<circ> snd) Z) else None) ` choices f A"

definition mbindS :: "('a \<Rightarrow> 'b multiset outcomes) \<Rightarrow> 'a multiset \<Rightarrow> 'b multiset outcomes" where
  "mbindS f A = (\<lambda>Z. if all_some Z then Some (\<Sum>z\<in>#Z. the (snd z)) else None) ` choices f A"

definition filterS :: "('a \<Rightarrow> bool outcomes) \<Rightarrow> 'a multiset \<Rightarrow> 'a multiset outcomes" where
  "filterS P A =
     (\<lambda>Z. if all_some Z then Some (image_mset fst (filter_mset (\<lambda>z. snd z = Some True) Z)) else None)
       ` choices P A"

lemma bindS_empty[simp]: "bindS {} f = {}"
  and bindS_insert[simp]: "bindS (insert u A) f = (case u of None \<Rightarrow> {None} | Some x \<Rightarrow> f x) \<union> bindS A f"
  by (auto simp: bindS_def)

lemma mem_bindS: "y \<in> bindS A f \<longleftrightarrow> (None \<in> A \<and> y = None) \<or> (\<exists>x. Some x \<in> A \<and> y \<in> f x)"
proof
  assume "y \<in> bindS A f"
  then obtain u where "u \<in> A" "y \<in> (case u of None \<Rightarrow> {None} | Some x \<Rightarrow> f x)"
    by (auto simp: bindS_def)
  then show "(None \<in> A \<and> y = None) \<or> (\<exists>x. Some x \<in> A \<and> y \<in> f x)" by (cases u) auto
next
  assume "(None \<in> A \<and> y = None) \<or> (\<exists>x. Some x \<in> A \<and> y \<in> f x)"
  then show "y \<in> bindS A f" unfolding bindS_def by (elim disjE conjE exE) force+
qed

lemma seqS_Nil[simp]: "seqS [] = {[]}"
  and seqS_Cons[simp]: "seqS (A # As) = (\<lambda>(x, xs). x # xs) ` (A \<times> seqS As)"
  by (auto simp: seqS_def list_all2_Cons2)

lemma image_Times_single_right[simp]: "f ` (A \<times> {b}) = (\<lambda>a. f (a, b)) ` A"
  and image_Times_single_left[simp]: "g ` ({a} \<times> B) = (\<lambda>b. g (a, b)) ` B"
  by force+

lemma mem_seqS: "xs \<in> seqS As \<longleftrightarrow> list_all2 (\<in>) xs As"
  by (simp add: seqS_def)

lemma seqS_map_single: "(\<And>x. x \<in> set xs \<Longrightarrow> f x = {g x}) \<Longrightarrow> seqS (map f xs) = {map g xs}"
  by (induction xs) auto

lemma mem_perms[simp]: "xs \<in> perms m \<longleftrightarrow> mset xs = m"
  by (simp add: perms_def)

lemma perms_empty[simp]: "perms {#} = {[]}"
  by (auto simp: perms_def)

lemma choices_empty[simp]: "choices f {#} = {{#}}"
  by (auto simp: choices_def)

lemma choices_single: "choices f {#x#} = (\<lambda>u. {#(x, u)#}) ` f x"
proof (intro set_eqI iffI)
  fix Z assume "Z \<in> choices f {#x#}"
  then have Z: "image_mset fst Z = {#x#}" "\<forall>z\<in>#Z. snd z \<in> f (fst z)" by (auto simp: choices_def)
  have "size Z = 1" using arg_cong[OF Z(1), of size] by simp
  then obtain z where "Z = {#z#}" using size_1_singleton_mset by blast
  then show "Z \<in> (\<lambda>u. {#(x, u)#}) ` f x" using Z by (cases z) auto
qed (auto simp: choices_def)

lemma mmapS_single[simp]: "mmapS f {#x#} = map_option (\<lambda>y. {#y#}) ` f x"
  by (force simp: mmapS_def choices_single all_some_def)

lemma mbindS_single[simp]: "mbindS f {#x#} = f x"
  by (force simp: mbindS_def choices_single all_some_def)

lemma mmapS_empty[simp]: "mmapS f {#} = {Some {#}}"
  by (simp add: mmapS_def all_some_def)

lemma mbindS_empty[simp]: "mbindS g {#} = {Some {#}}"
  by (simp add: mbindS_def all_some_def)

lemma filterS_empty[simp]: "filterS P {#} = {Some {#}}"
  by (simp add: filterS_def all_some_def)

lemma choices_add: "choices f (add_mset a A) = (\<lambda>(u, Z). add_mset (a, u) Z) ` (f a \<times> choices f A)"
proof (intro set_eqI iffI)
  fix Z assume "Z \<in> choices f (add_mset a A)"
  then have Z: "image_mset fst Z = add_mset a A" "\<forall>z\<in>#Z. snd z \<in> f (fst z)" by (auto simp: choices_def)
  obtain Z1 z where "Z = add_mset z Z1" "fst z = a" "image_mset fst Z1 = A"
    using msed_map_invR[OF Z(1)] by blast
  then show "Z \<in> (\<lambda>(u, Z). add_mset (a, u) Z) ` (f a \<times> choices f A)"
    using Z(2) by (cases z) (force simp: choices_def)
qed (auto simp: choices_def)

lemma mem_bindSI: "Some x \<in> A \<Longrightarrow> y \<in> f x \<Longrightarrow> y \<in> bindS A f"
  by (auto simp: mem_bindS)

lemma perms_imageI: "mset ys = m \<Longrightarrow> f ys \<in> f ` perms m"
  by simp

subsubsection \<open>Outcome sets are not empty\<close>

lemma bindS_ne: "A \<noteq> {} \<Longrightarrow> (\<And>x. f x \<noteq> {}) \<Longrightarrow> bindS A f \<noteq> {}"
  by (fastforce simp: bindS_def split: option.splits)

lemma seqS_ne: "(\<And>A. A \<in> set As \<Longrightarrow> A \<noteq> {}) \<Longrightarrow> seqS As \<noteq> {}"
  by (induction As) auto

lemma seqS_map_ne: "(\<And>v. v \<in> set vs \<Longrightarrow> g v \<noteq> {}) \<Longrightarrow> seqS (map g vs) \<noteq> {}"
  by (induction vs) auto

lemma perms_ne: "perms m \<noteq> {}"
  using ex_mset[of m] by auto

lemma choices_ne:
  assumes "\<And>x. x \<in># A \<Longrightarrow> f x \<noteq> {}"
  shows "choices f A \<noteq> {}"
proof -
  define g where "g x = (SOME y. y \<in> f x)" for x
  have "g x \<in> f x" if "x \<in># A" for x
    using assms[OF that] unfolding g_def by (auto intro: someI)
  then have "image_mset (\<lambda>x. (x, g x)) A \<in> choices f A"
    by (auto simp: choices_def multiset.map_comp comp_def)
  then show ?thesis by blast
qed

lemma mmapS_ne: "(\<And>x. x \<in># A \<Longrightarrow> f x \<noteq> {}) \<Longrightarrow> mmapS f A \<noteq> {}"
  unfolding mmapS_def image_is_empty by (rule choices_ne)

lemma mbindS_ne: "(\<And>x. x \<in># A \<Longrightarrow> g x \<noteq> {}) \<Longrightarrow> mbindS g A \<noteq> {}"
  unfolding mbindS_def image_is_empty by (rule choices_ne)

lemma filterS_ne: "(\<And>x. x \<in># A \<Longrightarrow> P x \<noteq> {}) \<Longrightarrow> filterS P A \<noteq> {}"
  unfolding filterS_def image_is_empty by (rule choices_ne)

fun lit_val :: "lit \<Rightarrow> cval" where
  "lit_val LNull = CNull"
| "lit_val (LBool b) = CBool b"
| "lit_val (LInt i) = CInt i"
| "lit_val (LFloat r) = CFloat r"
| "lit_val (LStr s) = CStr s"

fun gval_c :: "gval \<Rightarrow> cval" where
  "gval_c (GBool b) = CBool b"
| "gval_c (GInt i) = CInt i"
| "gval_c (GFloat r) = CFloat r"
| "gval_c (GStr s) = CStr s"

definition prop_c :: "gval option \<Rightarrow> cval" where
  "prop_c v = (case v of None \<Rightarrow> CNull | Some g \<Rightarrow> gval_c g)"

subsection \<open>Three-valued logic\<close>

fun is_bool3 :: "cval \<Rightarrow> bool" where
  "is_bool3 CNull = True" | "is_bool3 (CBool _) = True" | "is_bool3 _ = False"

fun k_and :: "cval \<Rightarrow> cval \<Rightarrow> cval" where
  "k_and (CBool False) _ = CBool False"
| "k_and _ (CBool False) = CBool False"
| "k_and (CBool True) (CBool True) = CBool True"
| "k_and _ _ = CNull"

fun k_or :: "cval \<Rightarrow> cval \<Rightarrow> cval" where
  "k_or (CBool True) _ = CBool True"
| "k_or _ (CBool True) = CBool True"
| "k_or (CBool False) (CBool False) = CBool False"
| "k_or _ _ = CNull"

fun k_xor :: "cval \<Rightarrow> cval \<Rightarrow> cval" where
  "k_xor (CBool a) (CBool b) = CBool (a \<noteq> b)"
| "k_xor _ _ = CNull"

fun k_not :: "cval \<Rightarrow> cval" where
  "k_not (CBool b) = CBool (\<not> b)"
| "k_not _ = CNull"

definition bool_op :: "(cval \<Rightarrow> cval \<Rightarrow> cval) \<Rightarrow> cval \<Rightarrow> cval \<Rightarrow> cval option" where
  "bool_op f a b = (if is_bool3 a \<and> is_bool3 b then Some (f a b) else None)"

subsection \<open>Equality\<close>

text \<open>\<open>=\<close>: \<open>null\<close> on either side gives \<open>null\<close>; Integer and Float compare
  numerically; lists of equal length compare element-wise with Kleene
  conjunction, lists of different length are different; nodes and
  relationships compare by identity; values of different types are
  different.\<close>

fun c_eq :: "cval \<Rightarrow> cval \<Rightarrow> cval" and c_eq_list :: "cval list \<Rightarrow> cval list \<Rightarrow> cval" where
  "c_eq CNull _ = CNull"
| "c_eq _ CNull = CNull"
| "c_eq (CBool a) (CBool b) = CBool (a = b)"
| "c_eq (CInt a) (CInt b) = CBool (a = b)"
| "c_eq (CInt a) (CFloat b) = CBool (of_int a = b)"
| "c_eq (CFloat a) (CInt b) = CBool (a = of_int b)"
| "c_eq (CFloat a) (CFloat b) = CBool (a = b)"
| "c_eq (CStr a) (CStr b) = CBool (a = b)"
| "c_eq (CNode a) (CNode b) = CBool (a = b)"
| "c_eq (CRel a) (CRel b) = CBool (a = b)"
| "c_eq (CList xs) (CList ys) = c_eq_list xs ys"
| "c_eq _ _ = CBool False"
| "c_eq_list [] [] = CBool True"
| "c_eq_list (x # xs) (y # ys) = k_and (c_eq x y) (c_eq_list xs ys)"
| "c_eq_list _ _ = CBool False"

lemma c_eq_null_right[simp]: "c_eq v CNull = CNull"
  by (cases v) simp_all

subsection \<open>Ordering\<close>

fun c_num :: "cval \<Rightarrow> real option" where
  "c_num (CInt i) = Some (of_int i)"
| "c_num (CFloat r) = Some r"
| "c_num _ = None"

fun rel_real :: "cbinop \<Rightarrow> real \<Rightarrow> real \<Rightarrow> bool" where
  "rel_real XLt x y = (x < y)"
| "rel_real XLe x y = (x \<le> y)"
| "rel_real XGt x y = (x > y)"
| "rel_real XGe x y = (x \<ge> y)"
| "rel_real _ _ _ = False"

fun rel_str :: "cbinop \<Rightarrow> string \<Rightarrow> string \<Rightarrow> bool" where
  "rel_str XLt x y = str_less x y"
| "rel_str XLe x y = (x = y \<or> str_less x y)"
| "rel_str XGt x y = str_less y x"
| "rel_str XGe x y = (x = y \<or> str_less y x)"
| "rel_str _ _ _ = False"

fun rel_bool :: "cbinop \<Rightarrow> bool \<Rightarrow> bool \<Rightarrow> bool" where
  "rel_bool XLt x y = (\<not> x \<and> y)"
| "rel_bool XLe x y = (x \<longrightarrow> y)"
| "rel_bool XGt x y = (x \<and> \<not> y)"
| "rel_bool XGe x y = (y \<longrightarrow> x)"
| "rel_bool _ _ _ = False"

fun is_scalar :: "cval \<Rightarrow> bool" where
  "is_scalar (CBool _) = True" | "is_scalar (CInt _) = True" | "is_scalar (CFloat _) = True"
| "is_scalar (CStr _) = True" | "is_scalar _ = False"

text \<open>\<open>&lt;\<close>, \<open>&lt;=\<close>, \<open>&gt;\<close>, \<open>&gt;=\<close>: \<open>null\<close> on either side gives \<open>null\<close>; numbers
  compare numerically, strings lexicographically, Booleans with
  \<open>false &lt; true\<close>; scalars of incomparable types give \<open>null\<close>.\<close>

definition c_order :: "cbinop \<Rightarrow> cval \<Rightarrow> cval \<Rightarrow> cval option" where
  "c_order op a b =
     (if a = CNull \<or> b = CNull then Some CNull
      else case (a, b) of
        (CStr x, CStr y) \<Rightarrow> Some (CBool (rel_str op x y))
      | (CBool x, CBool y) \<Rightarrow> Some (CBool (rel_bool op x y))
      | _ \<Rightarrow> (case (c_num a, c_num b) of
                (Some x, Some y) \<Rightarrow> Some (CBool (rel_real op x y))
              | _ \<Rightarrow> if is_scalar a \<and> is_scalar b then Some CNull else None))"

subsection \<open>Arithmetic\<close>

fun ar_i :: "cbinop \<Rightarrow> int \<Rightarrow> int \<Rightarrow> int" where
  "ar_i XAdd x y = x + y" | "ar_i XSub x y = x - y" | "ar_i XMul x y = x * y" | "ar_i _ _ _ = 0"

fun ar_r :: "cbinop \<Rightarrow> real \<Rightarrow> real \<Rightarrow> real" where
  "ar_r XAdd x y = x + y" | "ar_r XSub x y = x - y" | "ar_r XMul x y = x * y" | "ar_r _ _ _ = 0"

definition c_arith :: "cbinop \<Rightarrow> cval \<Rightarrow> cval \<Rightarrow> cval option" where
  "c_arith op a b =
     (if a = CNull \<or> b = CNull then Some CNull
      else case (a, b) of
        (CInt x, CInt y) \<Rightarrow> Some (CInt (ar_i op x y))
      | (CStr x, CStr y) \<Rightarrow> if op = XAdd then Some (CStr (x @ y)) else None
      | (CList x, CList y) \<Rightarrow> if op = XAdd then Some (CList (x @ y)) else None
      | _ \<Rightarrow> (case (c_num a, c_num b) of
                (Some x, Some y) \<Rightarrow> Some (CFloat (ar_r op x y))
              | _ \<Rightarrow> None))"

definition c_div :: "cval \<Rightarrow> cval \<Rightarrow> cval option" where
  "c_div a b =
     (if a = CNull \<or> b = CNull then Some CNull
      else case (a, b) of
        (CInt x, CInt y) \<Rightarrow> if y = 0 then None else Some (CInt (div_trunc x y))
      | _ \<Rightarrow> (case (c_num a, c_num b) of
                (Some x, Some y) \<Rightarrow> if y = 0 then None else Some (CFloat (x / y))
              | _ \<Rightarrow> None))"

text \<open>Float remainder truncates the quotient (Java/IEEE \<open>fmod\<close>): the result
  has the sign of the dividend.\<close>

definition real_rem :: "real \<Rightarrow> real \<Rightarrow> real" where
  "real_rem x y = x - y * of_int (if x / y \<ge> 0 then \<lfloor>x / y\<rfloor> else \<lceil>x / y\<rceil>)"

definition c_mod :: "cval \<Rightarrow> cval \<Rightarrow> cval option" where
  "c_mod a b =
     (if a = CNull \<or> b = CNull then Some CNull
      else case (a, b) of
        (CInt x, CInt y) \<Rightarrow> if y = 0 then None else Some (CInt (mod_trunc x y))
      | _ \<Rightarrow> (case (c_num a, c_num b) of
                (Some x, Some y) \<Rightarrow> if y = 0 then None else Some (CFloat (real_rem x y))
              | _ \<Rightarrow> None))"

text \<open>\<open>x IN l\<close>: \<open>true\<close> if some element equals \<open>x\<close>, otherwise \<open>null\<close> if some
  comparison is \<open>null\<close>, otherwise \<open>false\<close>.\<close>

definition c_in :: "cval \<Rightarrow> cval \<Rightarrow> cval option" where
  "c_in x l =
     (case l of
        CNull \<Rightarrow> Some CNull
      | CList ys \<Rightarrow>
          Some (if CBool True \<in> set (map (c_eq x) ys) then CBool True
                else if CNull \<in> set (map (c_eq x) ys) then CNull else CBool False)
      | _ \<Rightarrow> None)"

primrec c_binop :: "cbinop \<Rightarrow> cval \<Rightarrow> cval \<Rightarrow> cval option" where
  "c_binop XAnd a b = bool_op k_and a b"
| "c_binop XOr a b = bool_op k_or a b"
| "c_binop XXor a b = bool_op k_xor a b"
| "c_binop XEq a b = Some (c_eq a b)"
| "c_binop XNeq a b = Some (k_not (c_eq a b))"
| "c_binop XLt a b = c_order XLt a b"
| "c_binop XLe a b = c_order XLe a b"
| "c_binop XGt a b = c_order XGt a b"
| "c_binop XGe a b = c_order XGe a b"
| "c_binop XAdd a b = c_arith XAdd a b"
| "c_binop XSub a b = c_arith XSub a b"
| "c_binop XMul a b = c_arith XMul a b"
| "c_binop XDiv a b = c_div a b"
| "c_binop XMod a b = c_mod a b"
| "c_binop XIn a b = c_in a b"

fun c_not :: "cval \<Rightarrow> cval option" where
  "c_not v = (if is_bool3 v then Some (k_not v) else None)"

fun c_neg :: "cval \<Rightarrow> cval option" where
  "c_neg CNull = Some CNull"
| "c_neg (CInt i) = Some (CInt (- i))"
| "c_neg (CFloat r) = Some (CFloat (- r))"
| "c_neg _ = None"

subsection \<open>Functions\<close>

fun first_non_null :: "cval list \<Rightarrow> cval" where
  "first_non_null [] = CNull"
| "first_non_null (v # vs) = (if v = CNull then first_non_null vs else v)"

fun c_fun :: "cfun \<Rightarrow> cval list \<Rightarrow> cval option" where
  "c_fun FSize [CNull] = Some CNull"
| "c_fun FSize [CList xs] = Some (CInt (int (length xs)))"
| "c_fun FSize [CStr s] = Some (CInt (int (length s)))"
| "c_fun FHead [CNull] = Some CNull"
| "c_fun FHead [CList []] = Some CNull"
| "c_fun FHead [CList (x # xs)] = Some x"
| "c_fun FCoalesce vs = (if vs = [] then None else Some (first_non_null vs))"
| "c_fun FToFloat [CNull] = Some CNull"
| "c_fun FToFloat [CInt i] = Some (CFloat (of_int i))"
| "c_fun FToFloat [CFloat r] = Some (CFloat r)"
| "c_fun _ _ = None"

subsection \<open>Properties, labels and relationship types\<close>

fun c_prop :: "pgraph \<Rightarrow> cval \<Rightarrow> pkey \<Rightarrow> cval option" where
  "c_prop G CNull k = Some CNull"
| "c_prop G (CNode n) k = Some (prop_c (pg_nprops G n k))"
| "c_prop G (CRel r) k = Some (prop_c (pg_rprops G r k))"
| "c_prop G _ k = None"

fun c_haslabel :: "pgraph \<Rightarrow> cval \<Rightarrow> label \<Rightarrow> cval option" where
  "c_haslabel G CNull l = Some CNull"
| "c_haslabel G (CNode n) l = Some (CBool (l \<in> pg_labels G n))"
| "c_haslabel G (CRel \<rho>) l = Some (CBool (pg_type G \<rho> = l))"   \<comment> \<open>\<open>r:T\<close> (Neo4j 5)\<close>
| "c_haslabel G _ l = None"

subsection \<open>CASE, comprehension, quantifiers, reduce\<close>

text \<open>Searched CASE: the first WHEN whose condition is \<open>true\<close> selects its
  result; \<open>false\<close> and \<open>null\<close> fall through; a non-Boolean condition is an
  error.  Only the selected result is observed (lazy evaluation).\<close>

fun c_case :: "(cval option \<times> cval option) list \<Rightarrow> cval option \<Rightarrow> cval option" where
  "c_case [] d = d"
| "c_case ((c, r) # bs) d =
     (case c of
        Some (CBool True) \<Rightarrow> r
      | Some (CBool False) \<Rightarrow> c_case bs d
      | Some CNull \<Rightarrow> c_case bs d
      | _ \<Rightarrow> None)"

text \<open>Filter-and-map over the outcomes of the condition and the projection
  of each element: an element is kept iff its condition is \<open>true\<close>; the
  projection of a dropped element is not observed.\<close>

fun c_comp_o :: "(cval option \<times> cval option) list \<Rightarrow> cval list option" where
  "c_comp_o [] = Some []"
| "c_comp_o ((w, p) # zs) =
     (case w of
        Some (CBool True) \<Rightarrow> (case p of None \<Rightarrow> None | Some y \<Rightarrow> map_option (Cons y) (c_comp_o zs))
      | Some (CBool False) \<Rightarrow> c_comp_o zs
      | Some CNull \<Rightarrow> c_comp_o zs
      | _ \<Rightarrow> None)"

definition c_quant :: "quant \<Rightarrow> cval list \<Rightarrow> cval option" where
  "c_quant q ps =
     (if list_all is_bool3 ps then
        Some (case q of
          QAll \<Rightarrow> if CBool False \<in> set ps then CBool False
                  else if CNull \<in> set ps then CNull else CBool True
        | QAny \<Rightarrow> if CBool True \<in> set ps then CBool True
                  else if CNull \<in> set ps then CNull else CBool False
        | QNone \<Rightarrow> if CBool True \<in> set ps then CBool False
                  else if CNull \<in> set ps then CNull else CBool True)
      else None)"

fun c_reduce_s :: "(cval \<Rightarrow> cval \<Rightarrow> cval outcomes) \<Rightarrow> cval \<Rightarrow> cval list \<Rightarrow> cval outcomes" where
  "c_reduce_s f a [] = {Some a}"
| "c_reduce_s f a (v # vs) = bindS (f a v) (\<lambda>a'. c_reduce_s f a' vs)"

text \<open>A missing WHERE is \<open>true\<close>, a missing projection is the element.\<close>

definition wdefS :: "cval outcomes option \<Rightarrow> cval outcomes" where
  "wdefS w = (case w of None \<Rightarrow> {Some (CBool True)} | Some A \<Rightarrow> A)"

definition pdefS :: "cval \<Rightarrow> cval outcomes option \<Rightarrow> cval outcomes" where
  "pdefS v p = (case p of None \<Rightarrow> {Some v} | Some A \<Rightarrow> A)"

lemma wdefS_simps[simp]: "wdefS None = {Some (CBool True)}" "wdefS (Some A) = A"
  and pdefS_simps[simp]: "pdefS v None = {Some v}" "pdefS v (Some A) = A"
  by (simp_all add: wdefS_def pdefS_def)

lemma c_reduce_s_ne:
  assumes "\<And>a v. f a v \<noteq> {}"
  shows "c_reduce_s f a vs \<noteq> {}"
proof (induction vs arbitrary: a)
  case (Cons v vs)
  show ?case using bindS_ne[OF assms Cons.IH] by simp
qed simp

subsection \<open>Pattern matching\<close>

text \<open>
  Matching extends a record with bindings of the pattern variables.  A
  variable that is already bound must be bound to the matched node or
  relationship (so a variable bound to \<open>null\<close> matches nothing).  Within one
  MATCH all matched relationships are pairwise different (relationship
  isomorphism).  One match is produced per combination of graph elements.
\<close>

definition var_ok :: "crecord \<Rightarrow> vname option \<Rightarrow> cval \<Rightarrow> bool" where
  "var_ok r v c = (case v of None \<Rightarrow> True | Some x \<Rightarrow> r x = None \<or> r x = Some c)"

definition bindo :: "vname option \<Rightarrow> cval \<Rightarrow> crecord \<Rightarrow> crecord" where
  "bindo v c r = (case v of None \<Rightarrow> r | Some x \<Rightarrow> r(x \<mapsto> c))"

fun node_ok :: "pgraph \<Rightarrow> crecord \<Rightarrow> npat \<Rightarrow> nat \<Rightarrow> bool" where
  "node_ok G r (NPat v ls) n \<longleftrightarrow>
     n \<in> set (pg_nodes G) \<and> set ls \<subseteq> pg_labels G n \<and> var_ok r v (CNode n)"

fun ends :: "pgraph \<Rightarrow> dir \<Rightarrow> nat \<Rightarrow> nat \<times> nat" where
  "ends G DOut \<rho> = (pg_src G \<rho>, pg_tgt G \<rho>)"
| "ends G DIn \<rho> = (pg_tgt G \<rho>, pg_src G \<rho>)"

fun match_hops ::
  "pgraph \<Rightarrow> crecord \<times> nat list \<Rightarrow> nat \<Rightarrow> (rpat \<times> npat) list \<Rightarrow> (crecord \<times> nat list) list" where
  "match_hops G st cur [] = [st]"
| "match_hops G (r, used) cur ((RPat v ts d, np) # hs) =
     concat (map (\<lambda>\<rho>.
       if fst (ends G d \<rho>) = cur \<and> \<rho> \<notin> set used \<and> (ts = [] \<or> pg_type G \<rho> \<in> set ts)
          \<and> var_ok r v (CRel \<rho>)
       then (let r1 = bindo v (CRel \<rho>) r; m = snd (ends G d \<rho>) in
             if node_ok G r1 np m
             then match_hops G (bindo (npat_var np) (CNode m) r1, \<rho> # used) m hs
             else [])
       else []) (pg_rels G))"

fun match_path :: "pgraph \<Rightarrow> crecord \<times> nat list \<Rightarrow> ppat \<Rightarrow> (crecord \<times> nat list) list" where
  "match_path G (r, used) (PPat n0 hs) =
     concat (map (\<lambda>n. if node_ok G r n0 n
                      then match_hops G (bindo (npat_var n0) (CNode n) r, used) n hs
                      else []) (pg_nodes G))"

fun match_pats :: "pgraph \<Rightarrow> crecord \<times> nat list \<Rightarrow> ppat list \<Rightarrow> (crecord \<times> nat list) list" where
  "match_pats G st [] = [st]"
| "match_pats G st (p # ps) = concat (map (\<lambda>st'. match_pats G st' ps) (match_path G st p))"

definition matches :: "pgraph \<Rightarrow> crecord \<Rightarrow> ppat list \<Rightarrow> crecord list" where
  "matches G r ps = map fst (match_pats G (r, []) ps)"


subsection \<open>Kinds of pattern variables\<close>

text \<open>A pattern variable that is already bound must hold a node (in a node
  position) or a relationship (in a relationship position), or \<open>null\<close>.
  Anything else is a type error.\<close>

fun is_node :: "cval \<Rightarrow> bool" where "is_node (CNode _) = True" | "is_node _ = False"
fun is_rel :: "cval \<Rightarrow> bool" where "is_rel (CRel _) = True" | "is_rel _ = False"

definition bound_kind :: "crecord \<Rightarrow> vname option \<Rightarrow> (cval \<Rightarrow> bool) \<Rightarrow> bool" where
  "bound_kind r v P =
     (case v of None \<Rightarrow> True | Some x \<Rightarrow> (case r x of None \<Rightarrow> True | Some c \<Rightarrow> c = CNull \<or> P c))"

fun pat_kinds_ok :: "crecord \<Rightarrow> ppat \<Rightarrow> bool" where
  "pat_kinds_ok r (PPat n hs) \<longleftrightarrow>
     bound_kind r (npat_var n) is_node \<and>
     (\<forall>(rp, m)\<in>set hs. bound_kind r (rpat_var rp) is_rel \<and> bound_kind r (npat_var m) is_node)"

text \<open>In a pattern comprehension a wrong kind is a type error, and a pattern
  variable bound to \<open>null\<close> is outside the fragment; both give \<open>None\<close>.\<close>

definition pat_comp_ok :: "crecord \<Rightarrow> ppat \<Rightarrow> bool" where
  "pat_comp_ok r p \<longleftrightarrow> pat_kinds_ok r p \<and> (\<forall>x\<in>ppat_vars p. r x \<noteq> Some CNull)"

subsection \<open>Numeric domains\<close>

text \<open>
  Neo4j's numbers are 64-bit integers (overflow is an error) and IEEE-754
  doubles.  The semantics is parameterised by a numeric domain \<open>D\<close>, which
  says which integers and which reals are representable.  Every operation
  computes its exact mathematical result.  If the result is not
  representable, or an Integer operand of mixed Integer/Float arithmetic is
  not representable as a Float, the outcome is \<open>None\<close>.

  \<^item> \<open>exact_dom\<close>: all integers and all reals (idealised Cypher).
  \<^item> \<open>neo4j_dom\<close>: 64-bit integers and finite doubles.  IEEE arithmetic is
    correctly rounded, so when the exact result of \<open>+ - * /\<close> on doubles is
    a double it is the IEEE result, and \<open>%\<close> on doubles is always exact.
    The semantics therefore never returns a value that Neo4j does not
    return; overflow, rounding, infinities and NaN give \<open>None\<close> (no claim).
    Comparisons between Integer and Float are exact, as in Neo4j.
\<close>

record numdom =
  nd_int   :: "int \<Rightarrow> bool"
  nd_float :: "real \<Rightarrow> bool"

definition exact_dom :: numdom where
  "exact_dom = \<lparr>nd_int = (\<lambda>_. True), nd_float = (\<lambda>_. True)\<rparr>"

definition int64 :: "int \<Rightarrow> bool" where
  "int64 i \<longleftrightarrow> - (2 ^ 63) \<le> i \<and> i < 2 ^ 63"

text \<open>The finite doubles: \<open>m \<cdot> 2^e\<close> with a 53-bit significand; the exponent
  range covers the subnormals (\<open>e = -1074\<close>) and the largest finite double
  (\<open>(2^53 - 1) \<cdot> 2^971\<close>).\<close>

definition is_double :: "real \<Rightarrow> bool" where
  "is_double x \<longleftrightarrow>
     (\<exists>m e. \<bar>m\<bar> < 2 ^ 53 \<and> - 1074 \<le> e \<and> e \<le> 971 \<and>
            x = (if 0 \<le> e then real_of_int m * 2 ^ nat e else real_of_int m / 2 ^ nat (- e)))"

definition neo4j_dom :: numdom where
  "neo4j_dom = \<lparr>nd_int = int64, nd_float = is_double\<rparr>"

lemma exact_dom_simps[simp]: "nd_int exact_dom i" "nd_float exact_dom x"
  by (simp_all add: exact_dom_def)

fun in_dom :: "numdom \<Rightarrow> cval \<Rightarrow> bool" where
  "in_dom D (CInt i) = nd_int D i"
| "in_dom D (CFloat x) = nd_float D x"
| "in_dom D _ = True"

lemma in_dom_exact[simp]: "in_dom exact_dom c"
  by (cases c) simp_all

definition dchk :: "numdom \<Rightarrow> cval option \<Rightarrow> cval option" where
  "dchk D v = (case v of None \<Rightarrow> None | Some c \<Rightarrow> if in_dom D c then Some c else None)"

lemma dchk_exact[simp]: "dchk exact_dom v = v"
  by (simp add: dchk_def split: option.split)

fun is_arith :: "cbinop \<Rightarrow> bool" where
  "is_arith XAdd = True" | "is_arith XSub = True" | "is_arith XMul = True"
| "is_arith XDiv = True" | "is_arith XMod = True" | "is_arith _ = False"

text \<open>Mixed arithmetic converts the Integer operand to Float.\<close>

fun mixed_ok :: "numdom \<Rightarrow> cval \<Rightarrow> cval \<Rightarrow> bool" where
  "mixed_ok D (CInt i) (CFloat _) = nd_float D (of_int i)"
| "mixed_ok D (CFloat _) (CInt i) = nd_float D (of_int i)"
| "mixed_ok D _ _ = True"

lemma mixed_ok_exact[simp]: "mixed_ok exact_dom x y"
  by (cases x; cases y) simp_all

definition bin_in :: "numdom \<Rightarrow> cbinop \<Rightarrow> cval option \<Rightarrow> cval option \<Rightarrow> cval option" where
  "bin_in D op va vb =
     (case (va, vb) of
        (Some x, Some y) \<Rightarrow> if is_arith op \<longrightarrow> mixed_ok D x y then dchk D (c_binop op x y) else None
      | _ \<Rightarrow> None)"

lemma bin_in_exact[simp]:
  "bin_in exact_dom op va vb = (case (va, vb) of (Some x, Some y) \<Rightarrow> c_binop op x y | _ \<Rightarrow> None)"
  by (cases va; cases vb) (simp_all add: bin_in_def)

subsection \<open>Expressions\<close>

primrec ceval_in :: "numdom \<Rightarrow> pgraph \<Rightarrow> crecord \<Rightarrow> cexpr \<Rightarrow> cval outcomes" where
  "ceval_in D G r (ELit l) = {dchk D (Some (lit_val l))}"
| "ceval_in D G r (EVar x) = {r x}"
| "ceval_in D G r (EProp e k) = (\<lambda>u. dchk D (Option.bind u (\<lambda>v. c_prop G v k))) ` ceval_in D G r e"
| "ceval_in D G r (EHasLabel e l) = (\<lambda>u. Option.bind u (\<lambda>v. c_haslabel G v l)) ` ceval_in D G r e"
| "ceval_in D G r (EList es) = (\<lambda>os. map_option CList (those os)) ` seqS (map (ceval_in D G r) es)"
| "ceval_in D G r (ENot e) = (\<lambda>u. Option.bind u c_not) ` ceval_in D G r e"
| "ceval_in D G r (ENeg e) = (\<lambda>u. dchk D (Option.bind u c_neg)) ` ceval_in D G r e"
| "ceval_in D G r (EIsNull e) = map_option (\<lambda>v. CBool (v = CNull)) ` ceval_in D G r e"
| "ceval_in D G r (EIsNotNull e) = map_option (\<lambda>v. CBool (v \<noteq> CNull)) ` ceval_in D G r e"
| "ceval_in D G r (EBin op a b) = (\<lambda>(x, y). bin_in D op x y) ` (ceval_in D G r a \<times> ceval_in D G r b)"
| "ceval_in D G r (EFun f es) =
     (\<lambda>os. dchk D (Option.bind (those os) (c_fun f))) ` seqS (map (ceval_in D G r) es)"
| "ceval_in D G r (ECase bs d) =
     (\<lambda>((cs, vs), dv). c_case (zip cs vs) dv) `
       ((seqS (map fst (map (map_prod (ceval_in D G r) (ceval_in D G r)) bs)) \<times>
         seqS (map snd (map (map_prod (ceval_in D G r) (ceval_in D G r)) bs))) \<times>
        (case map_option (ceval_in D G r) d of None \<Rightarrow> {Some CNull} | Some A \<Rightarrow> A))"
| "ceval_in D G r (EListComp x l w p) =
     bindS (ceval_in D G r l) (\<lambda>lv. case lv of
        CNull \<Rightarrow> {Some CNull}
      | CList vs \<Rightarrow>
          (\<lambda>(ws, ps). map_option CList (c_comp_o (zip ws ps))) `
            (seqS (map (\<lambda>v. wdefS (map_option (ceval_in D G (r(x \<mapsto> v))) w)) vs) \<times>
             seqS (map (\<lambda>v. pdefS v (map_option (ceval_in D G (r(x \<mapsto> v))) p)) vs))
      | _ \<Rightarrow> {None})"
| "ceval_in D G r (EQuant q x l w) =
     bindS (ceval_in D G r l) (\<lambda>lv. case lv of
        CNull \<Rightarrow> {Some CNull}
      | CList vs \<Rightarrow>
          (\<lambda>os. Option.bind (those os) (c_quant q)) ` seqS (map (\<lambda>v. ceval_in D G (r(x \<mapsto> v)) w) vs)
      | _ \<Rightarrow> {None})"
| "ceval_in D G r (EReduce a i x l e) =
     bindS (ceval_in D G r i) (\<lambda>a0. bindS (ceval_in D G r l) (\<lambda>lv. case lv of
        CNull \<Rightarrow> {Some CNull}
      | CList vs \<Rightarrow> c_reduce_s (\<lambda>acc v. ceval_in D G (r(a \<mapsto> acc, x \<mapsto> v)) e) a0 vs
      | _ \<Rightarrow> {None}))"
| "ceval_in D G r (EPatComp p w e) =
     (if pat_comp_ok r p then
        bindS ((\<lambda>(ws, ps). c_comp_o (zip ws ps)) `
                 (seqS (map (\<lambda>r'. wdefS (map_option (ceval_in D G r') w)) (matches G r [p])) \<times>
                  seqS (map (\<lambda>r'. ceval_in D G r' e) (matches G r [p]))))
              (\<lambda>ys. (\<lambda>ys'. Some (CList ys')) ` perms (mset ys))
      else {None})"

text \<open>The exact semantics.\<close>

abbreviation ceval :: "pgraph \<Rightarrow> crecord \<Rightarrow> cexpr \<Rightarrow> cval outcomes" where
  "ceval \<equiv> ceval_in exact_dom"

lemma ceval_in_ne: "ceval_in D G r e \<noteq> {}"
proof (induction e arbitrary: r)
  case (EList es)
  have "seqS (map (ceval_in D G r) es) \<noteq> {}"
  proof (rule seqS_ne)
    fix A assume "A \<in> set (map (ceval_in D G r) es)"
    then obtain x where "x \<in> set es" "A = ceval_in D G r x" by auto
    then show "A \<noteq> {}" using EList.IH by simp
  qed
  then show ?case by simp
next
  case (EFun f es)
  have "seqS (map (ceval_in D G r) es) \<noteq> {}"
  proof (rule seqS_ne)
    fix A assume "A \<in> set (map (ceval_in D G r) es)"
    then obtain x where "x \<in> set es" "A = ceval_in D G r x" by auto
    then show "A \<noteq> {}" using EFun.IH by simp
  qed
  then show ?case by simp
next
  case (ECase bs d)
  have "seqS (map fst (map (map_prod (ceval_in D G r) (ceval_in D G r)) bs)) \<noteq> {}"
    using ECase.IH(1) by (intro seqS_ne) (fastforce simp: fsts.simps)
  moreover have "seqS (map snd (map (map_prod (ceval_in D G r) (ceval_in D G r)) bs)) \<noteq> {}"
    using ECase.IH(2) by (intro seqS_ne) (fastforce simp: snds.simps)
  moreover have "(case map_option (ceval_in D G r) d of None \<Rightarrow> {Some CNull} | Some A \<Rightarrow> A) \<noteq> {}"
    using ECase.IH(3) by (cases d) auto
  ultimately show ?case by simp
next
  case (EListComp x l w p)
  have W: "wdefS (map_option (ceval_in D G r') w) \<noteq> {}" for r'
    using EListComp.IH(2) by (cases w) auto
  have P: "pdefS v (map_option (ceval_in D G r') p) \<noteq> {}" for v r'
    using EListComp.IH(3) by (cases p) auto
  show ?case
    apply simp
    apply (rule bindS_ne[OF EListComp.IH(1)])
    using W P by (auto intro!: seqS_map_ne split: cval.split)
next
  case (EQuant q x l w)
  show ?case
    apply simp
    apply (rule bindS_ne[OF EQuant.IH(1)])
    using EQuant.IH(2) by (auto intro!: seqS_map_ne split: cval.split)
next
  case (EReduce a i x l e)
  show ?case
    apply simp
    apply (rule bindS_ne[OF EReduce.IH(1)])
    apply (rule bindS_ne[OF EReduce.IH(2)])
    using EReduce.IH(3) by (auto intro!: c_reduce_s_ne split: cval.split)
next
  case (EPatComp p w e)
  have W: "wdefS (map_option (ceval_in D G r') w) \<noteq> {}" for r'
    using EPatComp.IH(1) by (cases w) auto
  show ?case
  proof (cases "pat_comp_ok r p")
    case True
    show ?thesis
      using True apply simp
      apply (rule bindS_ne)
      using W EPatComp.IH(2) by (auto intro!: seqS_map_ne simp: perms_ne)
  qed simp
qed auto

subsection \<open>Equivalence classes for grouping and DISTINCT\<close>

text \<open>
  Grouping keys, DISTINCT rows and \<open>count/collect(DISTINCT e)\<close> identify
  values up to Cypher equivalence, which is structural equality except that
  numbers compare by value (\<open>1\<close> and \<open>1.0\<close>).  The semantics groups by
  structural equality, and returns \<open>None\<close> when two different values in the
  same grouping could be equivalent; there the representative that Neo4j
  outputs is not determined.  \<open>c_sim\<close> over-approximates equivalence (any
  Integer is similar to any Float), so the check is safe.
\<close>

fun c_sim :: "cval \<Rightarrow> cval \<Rightarrow> bool" and c_sim_list :: "cval list \<Rightarrow> cval list \<Rightarrow> bool" where
  "c_sim (CInt _) (CFloat _) = True"
| "c_sim (CFloat _) (CInt _) = True"
| "c_sim (CList xs) (CList ys) = c_sim_list xs ys"
| "c_sim a b = (a = b)"
| "c_sim_list [] [] = True"
| "c_sim_list (x # xs) (y # ys) = (c_sim x y \<and> c_sim_list xs ys)"
| "c_sim_list _ _ = False"

definition rec_sim :: "crecord \<Rightarrow> crecord \<Rightarrow> bool" where
  "rec_sim r1 r2 \<longleftrightarrow> (\<forall>x. rel_option c_sim (r1 x) (r2 x))"

definition ambiguous :: "('a \<Rightarrow> 'a \<Rightarrow> bool) \<Rightarrow> 'a set \<Rightarrow> bool" where
  "ambiguous R K \<longleftrightarrow> (\<exists>k1\<in>K. \<exists>k2\<in>K. k1 \<noteq> k2 \<and> R k1 k2)"

definition dedup :: "('a \<Rightarrow> 'a \<Rightarrow> bool) \<Rightarrow> 'a multiset \<Rightarrow> 'a multiset option" where
  "dedup R A = (if ambiguous R (set_mset A) then None else Some (mset_set (set_mset A)))"

lemma ambiguous_single[simp]: "\<not> ambiguous R {k}"
  by (simp add: ambiguous_def)

subsection \<open>Clauses\<close>

definition cwhere_in :: "numdom \<Rightarrow> pgraph \<Rightarrow> cexpr option \<Rightarrow> crecord \<Rightarrow> bool outcomes" where
  "cwhere_in D G w r =
     (case w of
        None \<Rightarrow> {Some True}
      | Some e \<Rightarrow> (\<lambda>u. case u of
                           Some (CBool b) \<Rightarrow> Some b
                         | Some CNull \<Rightarrow> Some False
                         | _ \<Rightarrow> None) ` ceval_in D G r e)"

text \<open>MATCH: a bound pattern variable of the wrong kind is an error.
  OPTIONAL MATCH: a record without any match (after WHERE) is kept, with
  the new pattern variables bound to \<open>null\<close>.\<close>

definition null_ext :: "crecord \<Rightarrow> ppat list \<Rightarrow> crecord" where
  "null_ext r ps = (\<lambda>x. if r x = None \<and> x \<in> (\<Union>p\<in>set ps. ppat_vars p) then Some CNull else r x)"

definition match_clause_in ::
  "numdom \<Rightarrow> pgraph \<Rightarrow> bool \<Rightarrow> ppat list \<Rightarrow> cexpr option \<Rightarrow> table \<Rightarrow> table outcomes" where
  "match_clause_in D G opt ps w T =
     mbindS (\<lambda>r.
       if list_all (pat_kinds_ok r) ps then
         map_option (\<lambda>ms. if opt \<and> ms = {#} then {#null_ext r ps#} else ms) `
           filterS (cwhere_in D G w) (mset (matches G r ps))
       else {None}) T"

text \<open>Projection.  Without aggregates, every row is projected.  With
  aggregates, the non-aggregate items are the grouping keys; there is one
  output row per distinct key, and a single row when there are no keys
  (also for an empty input table).  \<open>count(e)\<close> counts the non-null values
  of \<open>e\<close>, \<open>collect(e)\<close> lists them in any order, DISTINCT removes duplicates
  first, \<open>count( * )\<close> counts rows.\<close>

fun is_agg :: "item \<Rightarrow> bool" where
  "is_agg (IExpr _ _) = False" | "is_agg _ = True"

fun proj_row_in :: "numdom \<Rightarrow> pgraph \<Rightarrow> item list \<Rightarrow> crecord \<Rightarrow> crecord outcomes" where
  "proj_row_in D G [] r = {Some Map.empty}"
| "proj_row_in D G (IExpr e a # is) r =
     (\<lambda>p. case p of (Some v, Some m) \<Rightarrow> Some (m(a \<mapsto> v)) | _ \<Rightarrow> None) `
       (ceval_in D G r e \<times> proj_row_in D G is r)"
| "proj_row_in D G (_ # is) r = {None}"

definition key_items :: "item list \<Rightarrow> item list" where
  "key_items is = filter (Not \<circ> is_agg) is"

definition agg_value_in :: "numdom \<Rightarrow> pgraph \<Rightarrow> table \<Rightarrow> agg \<Rightarrow> bool \<Rightarrow> cexpr \<Rightarrow> cval outcomes" where
  "agg_value_in D G grp f d e =
     bindS (mmapS (\<lambda>r. ceval_in D G r e) grp) (\<lambda>vs.
       bindS {if d then dedup c_sim (filter_mset (\<lambda>v. v \<noteq> CNull) vs)
              else Some (filter_mset (\<lambda>v. v \<noteq> CNull) vs)} (\<lambda>vals.
         (\<lambda>c. dchk D (Some c)) `
           (case f of ACount \<Rightarrow> {CInt (int (size vals))} | ACollect \<Rightarrow> CList ` perms vals)))"

fun agg_row_in :: "numdom \<Rightarrow> pgraph \<Rightarrow> table \<Rightarrow> item list \<Rightarrow> crecord \<Rightarrow> crecord outcomes" where
  "agg_row_in D G grp [] m = {Some m}"
| "agg_row_in D G grp (IExpr _ _ # is) m = agg_row_in D G grp is m"
| "agg_row_in D G grp (IAgg f d e a # is) m =
     bindS (agg_value_in D G grp f d e) (\<lambda>v. agg_row_in D G grp is (m(a \<mapsto> v)))"
| "agg_row_in D G grp (ICountStar a # is) m =
     bindS {dchk D (Some (CInt (int (size grp))))} (\<lambda>v. agg_row_in D G grp is (m(a \<mapsto> v)))"

definition aggregate_in :: "numdom \<Rightarrow> pgraph \<Rightarrow> item list \<Rightarrow> table \<Rightarrow> table outcomes" where
  "aggregate_in D G is T =
     bindS (mmapS (\<lambda>r. map_option (\<lambda>k. (k, r)) ` proj_row_in D G (key_items is) r) T) (\<lambda>KT.
       (let keys = set_mset (image_mset fst KT);
            keys' = (if key_items is = [] then {Map.empty} else keys)
        in if ambiguous rec_sim keys' then {None}
           else mmapS (\<lambda>k. agg_row_in D G (image_mset snd (filter_mset (\<lambda>p. fst p = k) KT)) is k)
                      (mset_set keys')))"

definition project_in :: "numdom \<Rightarrow> pgraph \<Rightarrow> bool \<Rightarrow> item list \<Rightarrow> table \<Rightarrow> table outcomes" where
  "project_in D G d is T =
     bindS (if list_ex is_agg is then aggregate_in D G is T else mmapS (proj_row_in D G is) T)
       (\<lambda>T'. {if d then dedup rec_sim T' else Some T'})"

definition unwind_in :: "numdom \<Rightarrow> pgraph \<Rightarrow> cexpr \<Rightarrow> vname \<Rightarrow> table \<Rightarrow> table outcomes" where
  "unwind_in D G e x T =
     mbindS (\<lambda>r. (\<lambda>u. case u of
                         None \<Rightarrow> None
                       | Some (CList vs) \<Rightarrow> Some (mset (map (\<lambda>v. r(x \<mapsto> v)) vs))
                       | Some CNull \<Rightarrow> Some {#}
                       | Some v \<Rightarrow> Some {#r(x \<mapsto> v)#}) ` ceval_in D G r e) T"

primrec clause_sem_in :: "numdom \<Rightarrow> pgraph \<Rightarrow> clause \<Rightarrow> table \<Rightarrow> table outcomes" where
  "clause_sem_in D G (CMatch opt ps w) T = match_clause_in D G opt ps w T"
| "clause_sem_in D G (CWith d is w) T = bindS (project_in D G d is T) (filterS (cwhere_in D G w))"
| "clause_sem_in D G (CUnwind e x) T = unwind_in D G e x T"

fun clauses_sem_in :: "numdom \<Rightarrow> pgraph \<Rightarrow> clause list \<Rightarrow> table \<Rightarrow> table outcomes" where
  "clauses_sem_in D G [] T = {Some T}"
| "clauses_sem_in D G (c # cs) T = bindS (clause_sem_in D G c T) (clauses_sem_in D G cs)"

subsubsection \<open>Clause outcomes are not empty\<close>

lemma cwhere_in_ne: "cwhere_in D G w r \<noteq> {}"
  by (cases w) (simp_all add: cwhere_in_def ceval_in_ne)

lemma match_clause_in_ne: "match_clause_in D G opt ps w T \<noteq> {}"
  unfolding match_clause_in_def by (intro mbindS_ne) (simp add: filterS_ne cwhere_in_ne)

lemma proj_row_in_ne: "proj_row_in D G its r \<noteq> {}"
  by (induction D G its r rule: proj_row_in.induct) (simp_all add: ceval_in_ne)

lemma agg_value_in_ne: "agg_value_in D G grp f d e \<noteq> {}"
  unfolding agg_value_in_def
  by (intro bindS_ne mmapS_ne) (auto simp: ceval_in_ne perms_ne split: agg.split)

lemma agg_row_in_ne: "agg_row_in D G grp its m \<noteq> {}"
proof (induction D G grp its m rule: agg_row_in.induct)
  case (3 D G grp f d e a "is" m)
  show ?case
    by (simp only: agg_row_in.simps) (rule bindS_ne[OF agg_value_in_ne], use 3 in \<open>simp add: fun_upd_def\<close>)
next
  case (4 D G grp a "is" m)
  show ?case
    by (simp only: agg_row_in.simps) (rule bindS_ne, simp, use 4 in \<open>simp add: fun_upd_def\<close>)
qed simp_all

lemma aggregate_in_ne: "aggregate_in D G is T \<noteq> {}"
  unfolding aggregate_in_def Let_def
  by (intro bindS_ne mmapS_ne) (auto simp: proj_row_in_ne agg_row_in_ne intro!: mmapS_ne)

lemma project_in_ne: "project_in D G d is T \<noteq> {}"
  unfolding project_in_def by (intro bindS_ne) (auto simp: aggregate_in_ne proj_row_in_ne intro!: mmapS_ne)

lemma unwind_in_ne: "unwind_in D G e x T \<noteq> {}"
  unfolding unwind_in_def by (intro mbindS_ne) (simp add: ceval_in_ne)

lemma clause_sem_in_ne: "clause_sem_in D G c T \<noteq> {}"
proof (cases c)
  case (CWith d its w)
  have "bindS (project_in D G d its T) (filterS (cwhere_in D G w)) \<noteq> {}"
    by (rule bindS_ne[OF project_in_ne filterS_ne[OF cwhere_in_ne]])
  then show ?thesis using CWith by simp
qed (simp_all add: match_clause_in_ne unwind_in_ne)

lemma clauses_sem_in_ne: "clauses_sem_in D G cs T \<noteq> {}"
proof (induction cs arbitrary: T)
  case (Cons c cs)
  show ?case using bindS_ne[OF clause_sem_in_ne Cons.IH] by simp
qed simp

subsection \<open>Static well-formedness (semantic analysis)\<close>

text \<open>
  Neo4j rejects a query before running it if it uses an undefined variable,
  has two result columns with the same name or no column, UNWINDs into a
  variable that is already declared, uses a variable both as a node and as
  a relationship in one MATCH, repeats a relationship variable in one MATCH,
  or has a MATCH without pattern.  A rejected query has outcome \<open>None\<close>.
  Comprehension variables, \<open>reduce\<close> variables and new pattern variables of
  a pattern comprehension are local and may shadow outer variables.  A
  pattern comprehension must contain a relationship.
\<close>

definition ofv :: "vname set option \<Rightarrow> vname set" where
  "ofv s = (case s of None \<Rightarrow> {} | Some v \<Rightarrow> v)"

primrec fv :: "cexpr \<Rightarrow> vname set" where
  "fv (ELit l) = {}"
| "fv (EVar x) = {x}"
| "fv (EProp e k) = fv e"
| "fv (EHasLabel e l) = fv e"
| "fv (EList es) = \<Union> (set (map fv es))"
| "fv (ENot e) = fv e"
| "fv (ENeg e) = fv e"
| "fv (EIsNull e) = fv e"
| "fv (EIsNotNull e) = fv e"
| "fv (EBin op a b) = fv a \<union> fv b"
| "fv (EFun f es) = \<Union> (set (map fv es))"
| "fv (ECase bs d) = \<Union> ((\<lambda>(a, b). a \<union> b) ` set (map (map_prod fv fv) bs)) \<union> ofv (map_option fv d)"
| "fv (EListComp x l w p) = fv l \<union> ((ofv (map_option fv w) \<union> ofv (map_option fv p)) - {x})"
| "fv (EQuant q x l w) = fv l \<union> (fv w - {x})"
| "fv (EReduce a i x l e) = fv i \<union> fv l \<union> (fv e - {a, x})"
| "fv (EPatComp p w e) = (ofv (map_option fv w) \<union> fv e) - ppat_vars p"

fun opt_list :: "'a option \<Rightarrow> 'a list" where
  "opt_list None = []" | "opt_list (Some x) = [x]"

fun ppat_rvars :: "ppat \<Rightarrow> vname list" where
  "ppat_rvars (PPat n hs) = concat (map (\<lambda>(rp, m). opt_list (rpat_var rp)) hs)"

fun ppat_nvars :: "ppat \<Rightarrow> vname set" where
  "ppat_nvars (PPat n hs) = opt_set (npat_var n) \<union> (\<Union>(rp, m)\<in>set hs. opt_set (npat_var m))"

fun ppat_hops :: "ppat \<Rightarrow> (rpat \<times> npat) list" where
  "ppat_hops (PPat n hs) = hs"

definition pats_wf :: "ppat list \<Rightarrow> bool" where
  "pats_wf ps \<longleftrightarrow>
     ps \<noteq> [] \<and> distinct (concat (map ppat_rvars ps)) \<and>
     (\<Union>p\<in>set ps. ppat_nvars p) \<inter> set (concat (map ppat_rvars ps)) = {}"

definition oall :: "bool option \<Rightarrow> bool" where
  "oall b = (case b of None \<Rightarrow> True | Some x \<Rightarrow> x)"

text \<open>\<open>pc_wf e\<close>: every pattern comprehension in \<open>e\<close> is well formed.\<close>

primrec pc_wf :: "cexpr \<Rightarrow> bool" where
  "pc_wf (ELit l) = True"
| "pc_wf (EVar x) = True"
| "pc_wf (EProp e k) = pc_wf e"
| "pc_wf (EHasLabel e l) = pc_wf e"
| "pc_wf (EList es) = (\<forall>b\<in>set (map pc_wf es). b)"
| "pc_wf (ENot e) = pc_wf e"
| "pc_wf (ENeg e) = pc_wf e"
| "pc_wf (EIsNull e) = pc_wf e"
| "pc_wf (EIsNotNull e) = pc_wf e"
| "pc_wf (EBin op a b) = (pc_wf a \<and> pc_wf b)"
| "pc_wf (EFun f es) = (\<forall>b\<in>set (map pc_wf es). b)"
| "pc_wf (ECase bs d) =
     ((\<forall>(a, b)\<in>set (map (map_prod pc_wf pc_wf) bs). a \<and> b) \<and> oall (map_option pc_wf d))"
| "pc_wf (EListComp x l w p) = (pc_wf l \<and> oall (map_option pc_wf w) \<and> oall (map_option pc_wf p))"
| "pc_wf (EQuant q x l w) = (pc_wf l \<and> pc_wf w)"
| "pc_wf (EReduce a i x l e) = (pc_wf i \<and> pc_wf l \<and> pc_wf e)"
| "pc_wf (EPatComp p w e) =
     (pats_wf [p] \<and> ppat_hops p \<noteq> [] \<and> oall (map_option pc_wf w) \<and> pc_wf e)"

definition expr_ok :: "vname set \<Rightarrow> cexpr \<Rightarrow> bool" where
  "expr_ok S e \<longleftrightarrow> fv e \<subseteq> S \<and> pc_wf e"

definition where_ok :: "vname set \<Rightarrow> cexpr option \<Rightarrow> bool" where
  "where_ok S w = (case w of None \<Rightarrow> True | Some e \<Rightarrow> expr_ok S e)"

fun item_alias :: "item \<Rightarrow> vname" where
  "item_alias (IExpr _ a) = a" | "item_alias (IAgg _ _ _ a) = a" | "item_alias (ICountStar a) = a"

fun item_ok :: "vname set \<Rightarrow> item \<Rightarrow> bool" where
  "item_ok S (IExpr e _) = expr_ok S e"
| "item_ok S (IAgg _ _ e _) = expr_ok S e"
| "item_ok S (ICountStar _) = True"

definition items_wf :: "vname set \<Rightarrow> item list \<Rightarrow> bool" where
  "items_wf S is \<longleftrightarrow> is \<noteq> [] \<and> distinct (map item_alias is) \<and> (\<forall>i\<in>set is. item_ok S i)"

text \<open>The variables in scope after a clause (\<open>None\<close>: rejected).\<close>

primrec clause_scope :: "vname set \<Rightarrow> clause \<Rightarrow> vname set option" where
  "clause_scope S (CMatch opt ps w) =
     (let S' = S \<union> (\<Union>p\<in>set ps. ppat_vars p) in
      if pats_wf ps \<and> where_ok S' w then Some S' else None)"
| "clause_scope S (CWith d is w) =
     (let S' = set (map item_alias is) in
      if items_wf S is \<and> where_ok S' w then Some S' else None)"
| "clause_scope S (CUnwind e x) =
     (if expr_ok S e \<and> x \<notin> S then Some (insert x S) else None)"

fun clauses_scope :: "vname set \<Rightarrow> clause list \<Rightarrow> vname set option" where
  "clauses_scope S [] = Some S"
| "clauses_scope S (c # cs) = Option.bind (clause_scope S c) (\<lambda>S'. clauses_scope S' cs)"

primrec query_wf :: "query \<Rightarrow> bool" where
  "query_wf (Query cs d is) = (case clauses_scope {} cs of None \<Rightarrow> False | Some S \<Rightarrow> items_wf S is)"

subsection \<open>Queries\<close>

text \<open>A well-formed query starts from the table with one empty record.\<close>

primrec run_query_in :: "numdom \<Rightarrow> pgraph \<Rightarrow> query \<Rightarrow> table outcomes" where
  "run_query_in D G (Query cs d is) =
     (if query_wf (Query cs d is)
      then bindS (clauses_sem_in D G cs {#Map.empty#}) (project_in D G d is)
      else {None})"

lemma run_query_in_ne: "run_query_in D G q \<noteq> {}"
  by (cases q) (simp add: bindS_ne[OF clauses_sem_in_ne project_in_ne])

text \<open>The exact semantics of clauses and queries, and Neo4j's numbers.\<close>

abbreviation "cwhere \<equiv> cwhere_in exact_dom"
abbreviation "match_clause \<equiv> match_clause_in exact_dom"
abbreviation "proj_row \<equiv> proj_row_in exact_dom"
abbreviation "agg_value \<equiv> agg_value_in exact_dom"
abbreviation "agg_row \<equiv> agg_row_in exact_dom"
abbreviation "aggregate \<equiv> aggregate_in exact_dom"
abbreviation "project \<equiv> project_in exact_dom"
abbreviation "unwind \<equiv> unwind_in exact_dom"
abbreviation "clause_sem \<equiv> clause_sem_in exact_dom"
abbreviation "clauses_sem \<equiv> clauses_sem_in exact_dom"
abbreviation "run_query \<equiv> run_query_in exact_dom"
abbreviation "run_query_neo4j \<equiv> run_query_in neo4j_dom"


section \<open>Characteristic Cypher behaviour\<close>

lemma cypher_null_comparison:
  "ceval G r (EBin XEq ENullE ENullE) = {Some CNull}"
  "ceval G r (EBin XNeq ENullE (ELit (LInt 1))) = {Some CNull}"
  "ceval G r (EBin XEq (ELit (LInt 1)) (ELit (LFloat 1))) = {Some (CBool True)}"
  "ceval G r (EBin XEq (ELit (LInt 1)) (ELit (LStr ''1''))) = {Some (CBool False)}"
  "ceval G r (EBin XLt (ELit (LInt 1)) ENullE) = {Some CNull}"
  "ceval G r (EBin XLt (ELit (LInt 1)) (ELit (LStr ''a''))) = {Some CNull}"
  by (simp_all add: c_order_def)

lemma cypher_list_equality:
  "ceval G r (EBin XEq (EList [ELit (LInt 1), ENullE]) (EList [ELit (LInt 1), ENullE])) = {Some CNull}"
  "ceval G r (EBin XEq (EList [ELit (LInt 2), ENullE]) (EList [ELit (LInt 1), ENullE])) = {Some (CBool False)}"
  "ceval G r (EBin XEq (EList [ELit (LInt 1)]) (EList [ELit (LInt 1), ELit (LInt 2)])) = {Some (CBool False)}"
  by simp_all

lemma cypher_kleene_logic:
  "ceval G r (EBin XAnd ENullE EFalse) = {Some (CBool False)}"
  "ceval G r (EBin XAnd ENullE ETrue) = {Some CNull}"
  "ceval G r (EBin XOr ENullE ETrue) = {Some (CBool True)}"
  "ceval G r (ENot ENullE) = {Some CNull}"
  "ceval G r (EBin XAnd (ELit (LInt 1)) ETrue) = {None}"
  by (simp_all add: bool_op_def)

lemma cypher_in_operator:
  "ceval G r (EBin XIn ENullE (EList [ELit (LInt 1)])) = {Some CNull}"
  "ceval G r (EBin XIn ENullE (EList [])) = {Some (CBool False)}"
  "ceval G r (EBin XIn (ELit (LInt 2)) (EList [ELit (LInt 1), ENullE])) = {Some CNull}"
  "ceval G r (EBin XIn (ELit (LInt 1)) (EList [ELit (LInt 1), ENullE])) = {Some (CBool True)}"
  by (simp_all add: c_in_def)

lemma cypher_case_null_falls_through:
  "ceval G r (ECase [(ENullE, ELit (LInt 1))] (Some (ELit (LInt 2)))) = {Some (CInt 2)}"
  "ceval G r (ECase [(EFalse, ELit (LInt 1))] None) = {Some CNull}"
  "ceval G r (ECase [(ETrue, ELit (LInt 1))] (Some (EBin XDiv (ELit (LInt 1)) (ELit (LInt 0))))) = {Some (CInt 1)}"
  by (simp_all add: c_div_def)

lemma cypher_comprehension_and_quantifiers:
  "ceval G r (EListComp ''x'' (EList [ETrue, ENullE, EFalse]) (Some (EVar ''x'')) (Some (ELit (LInt 1))))
     = {Some (CList [CInt 1])}"
  "ceval G r (EQuant QAny ''x'' (EList [ENullE, EFalse]) (EVar ''x'')) = {Some CNull}"
  "ceval G r (EQuant QAll ''x'' (EList [ENullE, EFalse]) (EVar ''x'')) = {Some (CBool False)}"
  "ceval G r (EQuant QAll ''x'' (EList []) (EVar ''x'')) = {Some (CBool True)}"
  "ceval G r (EListComp ''x'' ENullE None None) = {Some CNull}"
  by (simp_all add: c_quant_def)

lemma cypher_division_and_remainder:
  "ceval G r (EBin XDiv (ELit (LInt (-7))) (ELit (LInt 2))) = {Some (CInt (-3))}"
  "ceval G r (EBin XMod (ELit (LInt (-7))) (ELit (LInt 2))) = {Some (CInt (-1))}"
  "ceval G r (EBin XDiv (ELit (LInt 1)) (ELit (LInt 0))) = {None}"
  "ceval G r (EBin XDiv ENullE (ELit (LInt 0))) = {Some CNull}"
  by (simp_all add: c_div_def c_mod_def div_trunc_def mod_trunc_def)

lemma cypher_float_remainder:
  "ceval G r (EBin XMod (ELit (LFloat (-15/2))) (ELit (LInt 2))) = {Some (CFloat (-3/2))}"
proof -
  have "\<lceil>(-15/2 :: real) / 2\<rceil> = -3" by (simp add: ceiling_eq_iff)
  then show ?thesis by (simp add: c_mod_def real_rem_def)
qed

lemma cypher_relationship_type_predicate:
  "ceval G [''r'' \<mapsto> CRel \<rho>] (EHasLabel (EVar ''r'') T) = {Some (CBool (pg_type G \<rho> = T))}"
  by simp

text \<open>64-bit integers: overflow is an error in Neo4j.\<close>

lemma cypher_integer_overflow:
  "ceval G r (EBin XAdd (ELit (LInt (2^63 - 1))) (ELit (LInt 1))) = {Some (CInt (2^63))}"
  "ceval_in neo4j_dom G r (EBin XAdd (ELit (LInt (2^63 - 1))) (ELit (LInt 1))) = {None}"
  "ceval_in neo4j_dom G r (EBin XAdd (ELit (LInt (2^63 - 2))) (ELit (LInt 1))) = {Some (CInt (2^63 - 1))}"
  by (simp_all add: c_arith_def neo4j_dom_def int64_def dchk_def bin_in_def)

text \<open>The order of \<open>collect\<close> is not determined, and it is chosen anew at
  every use: two \<open>collect\<close>s of the same values may list them in different
  orders.\<close>

lemma cypher_collect_any_order:
  "Some {#[''xs'' \<mapsto> CList [CInt 1, CInt 2], ''ys'' \<mapsto> CList [CInt 2, CInt 1]]#} \<in>
         project G False [IAgg ACollect False (EVar ''x'') ''xs'', IAgg ACollect False (EVar ''x'') ''ys'']
                 {#[''x'' \<mapsto> CInt 1], [''x'' \<mapsto> CInt 2]#}"
proof -
  let ?T = "{#[''x'' \<mapsto> CInt 1], [''x'' \<mapsto> CInt 2]#}"
  let ?its = "[IAgg ACollect False (EVar ''x'') ''xs'', IAgg ACollect False (EVar ''x'') ''ys'']"
  let ?row = "[''xs'' \<mapsto> CList [CInt 1, CInt 2], ''ys'' \<mapsto> CList [CInt 2, CInt 1]]"
  have MM: "mmapS (\<lambda>r. {r ''x''}) ?T = {Some {#CInt 1, CInt 2#}}"
    by (simp add: mmapS_def choices_add all_some_def)
  have AV: "agg_value G ?T ACollect False (EVar ''x'') = (\<lambda>ys. Some (CList ys)) ` perms {#CInt 1, CInt 2#}"
    by (simp add: agg_value_in_def MM image_image)
  have AV1: "Some (CList [CInt 1, CInt 2]) \<in> agg_value G ?T ACollect False (EVar ''x'')"
    and AV2: "Some (CList [CInt 2, CInt 1]) \<in> agg_value G ?T ACollect False (EVar ''x'')"
    unfolding AV by (rule perms_imageI; simp add: add_mset_commute)+
  have R: "Some ?row \<in> agg_row G ?T ?its Map.empty"
    apply (simp only: agg_row_in.simps)
    apply (rule mem_bindSI[OF AV1])
    apply (rule mem_bindSI[OF AV2])
    by simp
  have K: "mmapS (\<lambda>r. {Some (Map.empty, r)}) ?T =
           {Some {#(Map.empty, [''x'' \<mapsto> CInt 1]), (Map.empty, [''x'' \<mapsto> CInt 2])#}}"
    by (simp add: key_items_def mmapS_def choices_add all_some_def)
  have A: "aggregate G ?its ?T = map_option (\<lambda>y. {#y#}) ` agg_row G ?T ?its Map.empty"
    by (simp add: aggregate_in_def K key_items_def ambiguous_def)
  have AG: "Some {#?row#} \<in> aggregate G ?its ?T"
    unfolding A by (rule rev_image_eqI[OF R]) simp
  have "project G False ?its ?T = bindS (aggregate G ?its ?T) (\<lambda>T'. {Some T'})"
    by (simp add: project_in_def)
  then show ?thesis by (simp only:) (rule mem_bindSI[OF AG], simp)
qed

lemma cypher_aggregation_on_empty_table:
  "project G False [ICountStar ''n'', IAgg ACollect False (EVar ''x'') ''xs''] {#} =
   {Some {#[''n'' \<mapsto> CInt 0, ''xs'' \<mapsto> CList []]#}}"
  "project G False [IExpr (EVar ''k'') ''k'', ICountStar ''n''] {#} = {Some {#}}"
  by (simp_all add: project_in_def aggregate_in_def key_items_def agg_value_in_def ambiguous_def)

lemma cypher_distinct_numbers_unspecified:
  "project G True [IExpr (EVar ''x'') ''y''] {#[''x'' \<mapsto> CInt 1], [''x'' \<mapsto> CFloat 1]#} = {None}"
proof -
  let ?k1 = "[''y'' \<mapsto> CInt 1]" and ?k2 = "[''y'' \<mapsto> CFloat 1]"
  have P: "mmapS (proj_row G [IExpr (EVar ''x'') ''y'']) {#[''x'' \<mapsto> CInt 1], [''x'' \<mapsto> CFloat 1]#} =
           {Some {#?k1, ?k2#}}"
    by (simp add: mmapS_def choices_add all_some_def)
  have "rec_sim ?k1 ?k2" by (simp add: rec_sim_def)
  moreover have "?k1 \<noteq> ?k2" by (auto simp: fun_eq_iff)
  ultimately have "ambiguous rec_sim (set_mset {#?k1, ?k2#})" unfolding ambiguous_def by auto
  then show ?thesis by (simp add: project_in_def P dedup_def)
qed

lemma cypher_optional_match_without_match:
  assumes "pg_nodes G = []"
  shows "clause_sem G (CMatch True [PPat (NPat (Some ''n'') [''L'']) []] None) {#Map.empty#} =
         {Some {#[''n'' \<mapsto> CNull]#}}"
    and "clause_sem G (CMatch False [PPat (NPat (Some ''n'') [''L'']) []] None) {#Map.empty#} =
         {Some {#}}"
  using assms
  by (auto simp: match_clause_in_def matches_def null_ext_def opt_set_def bound_kind_def fun_eq_iff)

lemma cypher_match_wrong_kind:
  "clause_sem G (CMatch False [PPat (NPat (Some ''n'') []) []] None) {#[''n'' \<mapsto> CInt 1]#} = {None}"
  by (simp add: match_clause_in_def bound_kind_def)

lemma cypher_semantic_errors:
  "\<not> query_wf (Query [] False [IExpr (ELit (LInt 1)) ''x'', IExpr (ELit (LInt 2)) ''x''])"
  "\<not> query_wf (Query [] False [IExpr (EVar ''n'') ''x''])"
  "\<not> query_wf (Query [CUnwind (EList []) ''x'', CUnwind (EList []) ''x''] False [IExpr (EVar ''x'') ''x''])"
  "query_wf (Query [CUnwind (EList []) ''x''] False [IExpr (EListComp ''x'' (EVar ''x'') None None) ''y''])"
  by (simp_all add: items_wf_def expr_ok_def where_ok_def ofv_def oall_def)

end
