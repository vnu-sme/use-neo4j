theory Semantics
  imports Compile
begin

section \<open>Semantic values and environments\<close>

datatype sem_value =
    SUndefined
  | SBool bool
  | SInt int
  | SReal real
  | SString string
  | SObject oid
  | SCollection "sem_value list"

type_synonym sem_env = "(vname \<times> sem_value) list"

fun sem_lookup :: "sem_env \<Rightarrow> vname \<Rightarrow> sem_value" where
  "sem_lookup [] x = SUndefined"
| "sem_lookup ((y,v)#\<rho>) x = (if x = y then v else sem_lookup \<rho> x)"

fun sum_int_values :: "sem_value list \<Rightarrow> int option" where
  "sum_int_values [] = Some 0"
| "sum_int_values (x#xs) =
     (case x of
        SInt i \<Rightarrow> (case sum_int_values xs of Some n \<Rightarrow> Some (i + n) | None \<Rightarrow> None)
      | _ \<Rightarrow> None)"

primrec sem_unary :: "ocl_unop \<Rightarrow> sem_value \<Rightarrow> sem_value" where
  "sem_unary UNot v = (case v of SBool b \<Rightarrow> SBool (\<not> b) | _ \<Rightarrow> SUndefined)"
| "sem_unary UNeg v =
     (case v of SInt i \<Rightarrow> SInt (-i) | SReal r \<Rightarrow> SReal (-r)
      | _ \<Rightarrow> SUndefined)"
| "sem_unary UIsUndefined v = SBool (v = SUndefined)"
| "sem_unary USize v =
     (case v of SCollection xs \<Rightarrow> SInt (int (length xs)) | _ \<Rightarrow> SUndefined)"
| "sem_unary UIsEmpty v =
     (case v of SCollection xs \<Rightarrow> SBool (xs = []) | _ \<Rightarrow> SUndefined)"
| "sem_unary UNotEmpty v =
     (case v of SCollection xs \<Rightarrow> SBool (xs \<noteq> []) | _ \<Rightarrow> SUndefined)"
| "sem_unary USum v =
     (case v of
        SCollection xs \<Rightarrow>
          (case sum_int_values xs of Some n \<Rightarrow> SInt n | None \<Rightarrow> SUndefined)
      | _ \<Rightarrow> SUndefined)"

lemma sum_empty: "sem_unary USum (SCollection []) = SInt 0"
  by simp

lemma sum_bag_duplicates:
  "sem_unary USum (SCollection [SInt 2, SInt 2, SInt 3]) = SInt 7"
  by simp

lemma sum_undefined_element:
  "sem_unary USum (SCollection [SInt 2, SUndefined]) = SUndefined"
  by simp

fun sem_as_real :: "sem_value \<Rightarrow> real option" where
  "sem_as_real (SInt i) = Some (of_int i)"
| "sem_as_real (SReal r) = Some r"
| "sem_as_real _ = None"

definition sem_num_compare ::
  "(real \<Rightarrow> real \<Rightarrow> bool) \<Rightarrow> sem_value \<Rightarrow> sem_value \<Rightarrow> sem_value" where
  "sem_num_compare f a b =
     (case (sem_as_real a, sem_as_real b) of
        (Some x, Some y) \<Rightarrow> SBool (f x y)
      | _ \<Rightarrow> SUndefined)"

text \<open>
  String ordering is lexicographic on character codes, as in USE (Java
  String.compareTo) for the characters representable by HOL char.  A proper
  prefix is smaller than the longer string.  That the Neo4j backend orders
  strings the same way is an assumption about the backend, not proved here.
\<close>

fun ocl_str_less :: "string \<Rightarrow> string \<Rightarrow> bool" where
  "ocl_str_less [] ys = (ys \<noteq> [])"
| "ocl_str_less (x#xs) [] = False"
| "ocl_str_less (x#xs) (y#ys) =
     ((of_char x :: nat) < of_char y \<or> (x = y \<and> ocl_str_less xs ys))"

definition sem_compare ::
  "(real \<Rightarrow> real \<Rightarrow> bool) \<Rightarrow> (string \<Rightarrow> string \<Rightarrow> bool) \<Rightarrow>
   sem_value \<Rightarrow> sem_value \<Rightarrow> sem_value" where
  "sem_compare f g a b =
     (case (a, b) of
        (SString x, SString y) \<Rightarrow> SBool (g x y)
      | _ \<Rightarrow> sem_num_compare f a b)"

definition sem_num_arith ::
  "(int \<Rightarrow> int \<Rightarrow> int) \<Rightarrow>
   (real \<Rightarrow> real \<Rightarrow> real) \<Rightarrow>
   sem_value \<Rightarrow> sem_value \<Rightarrow> sem_value" where
  "sem_num_arith fi fr a b =
     (case (a,b) of
        (SInt x, SInt y) \<Rightarrow> SInt (fi x y)
      | _ \<Rightarrow> (case (sem_as_real a, sem_as_real b) of
                 (Some x, Some y) \<Rightarrow> SReal (fr x y)
               | _ \<Rightarrow> SUndefined))"

text \<open>
  USE's Integer div truncates the quotient toward zero.  Isabelle's signed
  div/mod use a different rounding convention for negative operands, so the
  OCL quotient and remainder are defined explicitly.  Evaluation below guards
  a zero divisor before calling either function.
\<close>

definition ocl_int_quot :: "int \<Rightarrow> int \<Rightarrow> int" where
  "ocl_int_quot a b =
     (if (a < 0) \<noteq> (b < 0) then - (abs a div abs b)
      else abs a div abs b)"

definition ocl_int_rem :: "int \<Rightarrow> int \<Rightarrow> int" where
  "ocl_int_rem a b = a - b * ocl_int_quot a b"

lemma ocl_int_signed_examples:
  "ocl_int_quot (-5) 2 = -2 \<and>
   ocl_int_rem (-5) 2 = -1 \<and>
   ocl_int_quot 5 (-2) = -2 \<and>
   ocl_int_rem 5 (-2) = 1"
  by (simp add: ocl_int_quot_def ocl_int_rem_def)

definition sem_equal :: "sem_value \<Rightarrow> sem_value \<Rightarrow> bool" where
  "sem_equal a b =
     (case (a,b) of
        (SUndefined, SUndefined) \<Rightarrow> True
      | (SUndefined, _) \<Rightarrow> False
      | (_, SUndefined) \<Rightarrow> False
      | (SInt x, SReal y) \<Rightarrow> (of_int x = y)
      | (SReal x, SInt y) \<Rightarrow> (x = of_int y)
      | (SCollection xs, SCollection ys) \<Rightarrow>
          (\<forall>v. count_list xs v = count_list ys v)
      | _ \<Rightarrow> (a = b))"

definition sem_occurrences :: "sem_value list \<Rightarrow> sem_value \<Rightarrow> nat" where
  "sem_occurrences xs v = length (filter (\<lambda>x. sem_equal x v) xs)"

text \<open>
  Boolean connectives use three-valued dominance: False dominates conjunction,
  True dominates disjunction, and a False antecedent or True consequent makes
  implication True.  Equality follows USE's total equality on the single
  internal undefined value: undefined equals itself, but no defined value.
\<close>

primrec sem_binary :: "ocl_binop \<Rightarrow> sem_value \<Rightarrow> sem_value \<Rightarrow> sem_value" where
  "sem_binary BAnd a b =
     (case (a,b) of
        (SBool False, _) \<Rightarrow> SBool False
      | (_, SBool False) \<Rightarrow> SBool False
      | (SBool True, SBool True) \<Rightarrow> SBool True
      | _ \<Rightarrow> SUndefined)"
| "sem_binary BOr a b =
     (case (a,b) of
        (SBool True, _) \<Rightarrow> SBool True
      | (_, SBool True) \<Rightarrow> SBool True
      | (SBool False, SBool False) \<Rightarrow> SBool False
      | _ \<Rightarrow> SUndefined)"
| "sem_binary BXor a b =
     (case (a,b) of
        (SBool x, SBool y) \<Rightarrow> SBool (x \<noteq> y)
      | _ \<Rightarrow> SUndefined)"
| "sem_binary BImplies a b =
     (case (a,b) of
        (SBool False, _) \<Rightarrow> SBool True
      | (_, SBool True) \<Rightarrow> SBool True
      | (SBool True, SBool False) \<Rightarrow> SBool False
      | _ \<Rightarrow> SUndefined)"
| "sem_binary BEq a b = SBool (sem_equal a b)"
| "sem_binary BNeq a b = SBool (\<not> sem_equal a b)"
| "sem_binary BCount a b =
     (case a of SCollection xs \<Rightarrow> SInt (int (sem_occurrences xs b))
      | _ \<Rightarrow> SInt 0)"
| "sem_binary BIncludes a b =
     (case a of SCollection xs \<Rightarrow> SBool (sem_occurrences xs b > 0)
      | _ \<Rightarrow> SBool False)"
| "sem_binary BExcludes a b =
     (case a of SCollection xs \<Rightarrow> SBool (sem_occurrences xs b = 0)
      | _ \<Rightarrow> SBool False)"
| "sem_binary BLt a b =
     sem_compare (\<lambda>x y. x < y) (\<lambda>x y. ocl_str_less x y) a b"
| "sem_binary BLe a b =
     sem_compare (\<lambda>x y. x \<le> y) (\<lambda>x y. \<not> ocl_str_less y x) a b"
| "sem_binary BGt a b =
     sem_compare (\<lambda>x y. x > y) (\<lambda>x y. ocl_str_less y x) a b"
| "sem_binary BGe a b =
     sem_compare (\<lambda>x y. x \<ge> y) (\<lambda>x y. \<not> ocl_str_less x y) a b"
| "sem_binary BAdd a b =
     sem_num_arith (\<lambda>x y. x + y) (\<lambda>x y. x + y) a b"
| "sem_binary BSub a b =
     sem_num_arith (\<lambda>x y. x - y) (\<lambda>x y. x - y) a b"
| "sem_binary BMul a b =
     sem_num_arith (\<lambda>x y. x * y) (\<lambda>x y. x * y) a b"
| "sem_binary BIntDiv a b =
     (case (a,b) of
        (SInt x, SInt y) \<Rightarrow>
          if y = 0 then SUndefined else SInt (ocl_int_quot x y)
      | _ \<Rightarrow> SUndefined)"
| "sem_binary BIntMod a b =
     (case (a,b) of
        (SInt x, SInt y) \<Rightarrow>
          if y = 0 then SUndefined else SInt (ocl_int_rem x y)
      | _ \<Rightarrow> SUndefined)"

lemma real_arithmetic:
  "sem_binary BAdd (SReal 2) (SReal 3) = SReal 5"
  by (simp add: sem_num_arith_def)

lemma mixed_arithmetic:
  "sem_binary BMul (SInt 2) (SReal 3) = SReal 6"
  by (simp add: sem_num_arith_def)

lemma mixed_numeric_equality:
  "sem_binary BEq (SInt 2) (SReal 2) = SBool True"
  by (simp add: sem_equal_def)

lemma undefined_equality:
  "sem_binary BEq SUndefined SUndefined = SBool True"
  "sem_binary BEq SUndefined (SInt n) = SBool False"
  "sem_binary BEq (SInt n) SUndefined = SBool False"
  "sem_binary BNeq SUndefined SUndefined = SBool False"
  "sem_binary BNeq SUndefined (SInt n) = SBool True"
  "sem_binary BNeq (SInt n) SUndefined = SBool True"
  by (simp_all add: sem_equal_def)

lemma xor_undefined_and_defined:
  "sem_binary BXor SUndefined (SBool False) = SUndefined"
  "sem_binary BXor (SBool True) SUndefined = SUndefined"
  "sem_binary BXor (SBool True) (SBool False) = SBool True"
  "sem_binary BXor (SBool True) (SBool True) = SBool False"
  by simp_all

lemma collection_equality_by_multiplicity:
  "sem_binary BEq (SCollection xs) (SCollection ys) =
   SBool (\<forall>v. count_list xs v = count_list ys v)"
  "sem_binary BNeq (SCollection xs) (SCollection ys) =
   SBool (\<exists>v. count_list xs v \<noteq> count_list ys v)"
  by (simp_all add: sem_equal_def)

lemma distinct_count_list:
  assumes "distinct xs"
  shows "count_list xs v = (if v \<in> set xs then 1 else 0)"
  using assms by (induction xs) auto

lemma set_collection_equality:
  assumes "distinct xs" "distinct ys"
  shows "sem_binary BEq (SCollection xs) (SCollection ys) =
         SBool (set xs = set ys)"
  using assms distinct_count_list[OF assms(1)] distinct_count_list[OF assms(2)]
  by (auto simp: sem_equal_def)

lemma bag_equality_counts_duplicates:
  "sem_binary BEq (SCollection [SObject x, SObject x])
                 (SCollection [SObject x]) = SBool False"
  by (simp add: sem_equal_def)

lemma mixed_numeric_order:
  "sem_binary BLt (SInt 2) (SReal 3) = SBool True"
  by (simp add: sem_compare_def sem_num_compare_def)

lemma string_order_lexicographic:
  "sem_binary BLt (SString ''abc'') (SString ''abd'') = SBool True"
  "sem_binary BLt (SString ''ab'') (SString ''abc'') = SBool True"
  "sem_binary BGe (SString ''b'') (SString ''abc'') = SBool True"
  "sem_binary BLe (SString ''abc'') (SString ''abc'') = SBool True"
  by (simp_all add: sem_compare_def)

lemma string_order_undefined:
  "sem_binary BLt (SString s) SUndefined = SUndefined"
  "sem_binary BLt SUndefined (SString s) = SUndefined"
  by (simp_all add: sem_compare_def sem_num_compare_def)

fun sem_select :: "sem_value list \<Rightarrow> (sem_value \<Rightarrow> sem_value) \<Rightarrow> sem_value list" where
  "sem_select [] f = []"
| "sem_select (x#xs) f =
     (if f x = SBool True then x # sem_select xs f else sem_select xs f)"

lemma sem_select_filter:
  "sem_select xs f = filter (\<lambda>v. f v = SBool True) xs"
  by (induction xs) simp_all

lemma sem_select_preserves_set_distinctness:
  assumes "distinct xs"
  shows "distinct (sem_select xs f)"
  using assms by (simp add: sem_select_filter)

text \<open>
  Reject keeps an occurrence exactly when its predicate is not True.  This
  includes an undefined predicate, as in the USE iterator semantics.  A list
  retains the occurrences of a Bag, while distinct lists represent Sets.
\<close>

definition sem_reject ::
  "sem_value list \<Rightarrow> (sem_value \<Rightarrow> sem_value) \<Rightarrow> sem_value list" where
  "sem_reject xs f = filter (\<lambda>v. f v \<noteq> SBool True) xs"

lemma reject_predicate_as_inequality:
  "sem_binary BNeq v (SBool True) = SBool (v \<noteq> SBool True)"
  by (cases v) (simp_all add: sem_equal_def)

lemma sem_reject_desugaring:
  "sem_select xs (\<lambda>v. sem_binary BNeq (f v) (SBool True)) =
   sem_reject xs f"
  by (simp only: sem_reject_def sem_select_filter reject_predicate_as_inequality;
      simp)

lemma sem_reject_undefined_predicate:
  "sem_reject [v] (\<lambda>_. SUndefined) = [v]"
  by (simp add: sem_reject_def)

lemma sem_reject_bag_multiplicity:
  "count_list (sem_reject xs f) v =
   (if f v \<noteq> SBool True then count_list xs v else 0)"
  by (induction xs) (auto simp: sem_reject_def)

lemma sem_reject_preserves_set_distinctness:
  assumes "distinct xs"
  shows "distinct (sem_reject xs f)"
  using assms by (simp add: sem_reject_def)

text \<open>
  USE evaluates an undefined iterator predicate as False. Therefore exists
  succeeds exactly when some predicate is True, while forAll succeeds exactly
  when every predicate is True. An undefined collection still evaluates to
  SUndefined in eval_core and eval_query below.
\<close>

fun sem_forall :: "sem_value list \<Rightarrow> (sem_value \<Rightarrow> sem_value) \<Rightarrow> sem_value" where
  "sem_forall [] f = SBool True"
| "sem_forall (x#xs) f =
     (if f x = SBool True then sem_forall xs f
      else SBool False)"

fun sem_exists :: "sem_value list \<Rightarrow> (sem_value \<Rightarrow> sem_value) \<Rightarrow> sem_value" where
  "sem_exists [] f = SBool False"
| "sem_exists (x#xs) f =
     (if f x = SBool True then SBool True
      else sem_exists xs f)"

lemma sem_forall_undefined_predicate:
  "sem_forall [x] (\<lambda>_. SUndefined) = SBool False"
  by simp

lemma sem_exists_undefined_predicate:
  "sem_exists [x] (\<lambda>_. SUndefined) = SBool False"
  by simp

text \<open>USE-OCL2CYPHER-2026-11: predicate completion is observable,
  including under Boolean negation. These equations are over the formal
  list evaluator, not a refinement theorem for the Java implementation.\<close>

lemma use_exists_observation_contract:
  "sem_exists xs f = SBool (\<exists>x\<in>set xs. f x = SBool True)"
  by (induction xs) auto

lemma use_forall_observation_contract:
  "sem_forall xs f = SBool (\<forall>x\<in>set xs. f x = SBool True)"
  by (induction xs) auto

lemma use_bottom_collection_observation_contract:
  "sem_binary BCount SUndefined v = SInt 0"
  "sem_binary BIncludes SUndefined v = SBool False"
  "sem_binary BExcludes SUndefined v = SBool False"
  by simp_all

lemma use_negated_undefined_exists:
  "sem_unary UNot (sem_exists [x] (\<lambda>_. SUndefined)) = SBool True"
  by simp

section \<open>Independent Core and graph-query evaluators\<close>

text \<open>
  Attribute, navigation and extent lookup are parameters.  The source
  instantiation reads a snapshot; the target instantiation reads a property
  graph.  Keeping these observations independent prevents the correctness
  theorem from becoming true by definition.
\<close>

primrec eval_core ::
  "(oid \<Rightarrow> cname \<times> aname \<Rightarrow> sem_value) \<Rightarrow>
    (oid \<Rightarrow> nav_ref \<Rightarrow> collection_kind \<Rightarrow> sem_value list) \<Rightarrow>
   (cname \<Rightarrow> sem_value list) \<Rightarrow>
   oid \<Rightarrow> sem_env \<Rightarrow> core_expr \<Rightarrow> sem_value" where
  "eval_core A N X s \<rho> (CBool b) = SBool b"
| "eval_core A N X s \<rho> (CInt i) = SInt i"
| "eval_core A N X s \<rho> (CReal r) = SReal r"
| "eval_core A N X s \<rho> (CString x) = SString x"
| "eval_core A N X s \<rho> (CSelf c) = SObject s"
| "eval_core A N X s \<rho> (CVar x) = sem_lookup \<rho> x"
| "eval_core A N X s \<rho> (CLet x e b) =
     eval_core A N X s ((x, eval_core A N X s \<rho> e)#\<rho>) b"
| "eval_core A N X s \<rho> (CIf c t e) =
     (case eval_core A N X s \<rho> c of
        SBool True \<Rightarrow> eval_core A N X s \<rho> t
      | SBool False \<Rightarrow> eval_core A N X s \<rho> e
      | _ \<Rightarrow> SUndefined)"
| "eval_core A N X s \<rho> (CAttr e ak) =
     (case eval_core A N X s \<rho> e of SObject i \<Rightarrow> A i ak | _ \<Rightarrow> SUndefined)"
| "eval_core A N X s \<rho> (CNavOne e n) =
     (case eval_core A N X s \<rho> e of
        SObject i \<Rightarrow> (case N i n CKSet of [v] \<Rightarrow> v | _ \<Rightarrow> SUndefined)
      | _ \<Rightarrow> SUndefined)"
| "eval_core A N X s \<rho> (CNavMany k e n) =
     (case eval_core A N X s \<rho> e of
        SObject i \<Rightarrow> SCollection (N i n k) | _ \<Rightarrow> SUndefined)"
| "eval_core A N X s \<rho> (CScan c) = SCollection (X c)"
| "eval_core A N X s \<rho> (CUnary op e) = sem_unary op (eval_core A N X s \<rho> e)"
| "eval_core A N X s \<rho> (CBinary op a b) =
     sem_binary op (eval_core A N X s \<rho> a) (eval_core A N X s \<rho> b)"
| "eval_core A N X s \<rho> (CSelect src x b) =
     (case eval_core A N X s \<rho> src of
        SCollection xs \<Rightarrow>
          SCollection (sem_select xs (\<lambda>v. eval_core A N X s ((x,v)#\<rho>) b))
      | _ \<Rightarrow> SUndefined)"
| "eval_core A N X s \<rho> (CCollect src x b) =
     (case eval_core A N X s \<rho> src of
        SCollection xs \<Rightarrow>
          SCollection (map (\<lambda>v. eval_core A N X s ((x,v)#\<rho>) b) xs)
      | _ \<Rightarrow> SUndefined)"
| "eval_core A N X s \<rho> (CForAll src x b) =
     (case eval_core A N X s \<rho> src of
        SCollection xs \<Rightarrow> sem_forall xs (\<lambda>v. eval_core A N X s ((x,v)#\<rho>) b)
      | _ \<Rightarrow> SUndefined)"
| "eval_core A N X s \<rho> (CExists src x b) =
     (case eval_core A N X s \<rho> src of
        SCollection xs \<Rightarrow> sem_exists xs (\<lambda>v. eval_core A N X s ((x,v)#\<rho>) b)
      | _ \<Rightarrow> SUndefined)"

primrec eval_query ::
  "(oid \<Rightarrow> property_key \<Rightarrow> sem_value) \<Rightarrow>
   (oid \<Rightarrow> query_nav \<Rightarrow> sem_value list) \<Rightarrow>
   (graph_label \<Rightarrow> sem_value list) \<Rightarrow>
   oid \<Rightarrow> sem_env \<Rightarrow> q_expr \<Rightarrow> sem_value" where
  "eval_query A N X s \<rho> (QBool b) = SBool b"
| "eval_query A N X s \<rho> (QInt i) = SInt i"
| "eval_query A N X s \<rho> (QReal r) = SReal r"
| "eval_query A N X s \<rho> (QString x) = SString x"
| "eval_query A N X s \<rho> QSelf = SObject s"
| "eval_query A N X s \<rho> (QVar x) = sem_lookup \<rho> x"
| "eval_query A N X s \<rho> (QLet x e b) =
     eval_query A N X s ((x, eval_query A N X s \<rho> e)#\<rho>) b"
| "eval_query A N X s \<rho> (QIf c t e) =
     (case eval_query A N X s \<rho> c of
        SBool True \<Rightarrow> eval_query A N X s \<rho> t
      | SBool False \<Rightarrow> eval_query A N X s \<rho> e
      | _ \<Rightarrow> SUndefined)"
| "eval_query A N X s \<rho> (QProperty e k) =
     (case eval_query A N X s \<rho> e of SObject i \<Rightarrow> A i k | _ \<Rightarrow> SUndefined)"
| "eval_query A N X s \<rho> (QNavOne e n) =
     (case eval_query A N X s \<rho> e of
        SObject i \<Rightarrow> (case N i n of [v] \<Rightarrow> v | _ \<Rightarrow> SUndefined)
      | _ \<Rightarrow> SUndefined)"
| "eval_query A N X s \<rho> (QNavMany e n) =
     (case eval_query A N X s \<rho> e of
        SObject i \<Rightarrow> SCollection (N i n) | _ \<Rightarrow> SUndefined)"
| "eval_query A N X s \<rho> (QScan l) = SCollection (X l)"
| "eval_query A N X s \<rho> (QUnary op e) = sem_unary op (eval_query A N X s \<rho> e)"
| "eval_query A N X s \<rho> (QBinary op a b) =
     sem_binary op (eval_query A N X s \<rho> a) (eval_query A N X s \<rho> b)"
| "eval_query A N X s \<rho> (QFilter src x b) =
     (case eval_query A N X s \<rho> src of
        SCollection xs \<Rightarrow>
          SCollection (sem_select xs (\<lambda>v. eval_query A N X s ((x,v)#\<rho>) b))
      | _ \<Rightarrow> SUndefined)"
| "eval_query A N X s \<rho> (QCollect src x b) =
     (case eval_query A N X s \<rho> src of
        SCollection xs \<Rightarrow>
          SCollection (map (\<lambda>v. eval_query A N X s ((x,v)#\<rho>) b) xs)
      | _ \<Rightarrow> SUndefined)"
| "eval_query A N X s \<rho> (QForAll3 src x b) =
     (case eval_query A N X s \<rho> src of
        SCollection xs \<Rightarrow> sem_forall xs (\<lambda>v. eval_query A N X s ((x,v)#\<rho>) b)
      | _ \<Rightarrow> SUndefined)"
| "eval_query A N X s \<rho> (QExists3 src x b) =
     (case eval_query A N X s \<rho> src of
        SCollection xs \<Rightarrow> sem_exists xs (\<lambda>v. eval_query A N X s ((x,v)#\<rho>) b)
      | _ \<Rightarrow> SUndefined)"

section \<open>Semantic preservation of lowering\<close>

locale adequate_observations =
  fixes \<Sigma> :: rep_spec
    and source_attr :: "oid \<Rightarrow> cname \<times> aname \<Rightarrow> sem_value"
    and source_nav :: "oid \<Rightarrow> nav_ref \<Rightarrow> collection_kind \<Rightarrow> sem_value list"
    and source_scan :: "cname \<Rightarrow> sem_value list"
    and graph_attr :: "oid \<Rightarrow> property_key \<Rightarrow> sem_value"
    and graph_nav :: "oid \<Rightarrow> query_nav \<Rightarrow> sem_value list"
    and graph_scan :: "graph_label \<Rightarrow> sem_value list"
  assumes attr_adequate:
      "graph_attr i (sigma_attr_key \<Sigma> ak) = source_attr i ak"
    and nav_adequate:
      "graph_nav i (lower_nav \<Sigma> n k) = source_nav i n k"
    and scan_adequate:
      "graph_scan (sigma_class_label \<Sigma> c) = source_scan c"
begin

theorem lower_expr_semantic_preservation:
  "eval_query graph_attr graph_nav graph_scan self \<rho> (lower_expr \<Sigma> e) =
   eval_core source_attr source_nav source_scan self \<rho> e"
proof (induction e arbitrary: self \<rho>)
  case (CAttr e ak)
  then show ?case by (simp add: attr_adequate split: sem_value.splits)
next
  case (CNavOne e n)
  then show ?case by (simp add: nav_adequate split: sem_value.splits list.splits)
next
  case (CNavMany k e n)
  then show ?case by (simp add: nav_adequate split: sem_value.splits)
next
  case (CScan c)
  then show ?case by (simp add: scan_adequate)
qed (simp_all split: sem_value.splits list.splits bool.splits)

definition core_violations :: "core_invariant \<Rightarrow> oid set \<Rightarrow> oid set" where
  "core_violations CI context =
     {i \<in> context.
       eval_core source_attr source_nav source_scan i [] (core_inv_body CI)
         \<noteq> SBool True}"

definition query_violations :: "graph_query \<Rightarrow> oid set \<Rightarrow> oid set" where
  "query_violations q context =
     {i \<in> context.
       eval_query graph_attr graph_nav graph_scan i [] (query_predicate q)
         \<noteq> SBool True}"

theorem lower_invariant_preserves_violations:
  assumes "graph_context = source_context"
  shows "query_violations (lower_invariant \<Sigma> CI) graph_context =
         core_violations CI source_context"
  using assms lower_expr_semantic_preservation
  unfolding query_violations_def core_violations_def lower_invariant_def by auto

definition ocl_violations ::
  "ocl_model \<Rightarrow> ocl_invariant \<Rightarrow> oid set \<Rightarrow> oid set" where
  "ocl_violations M I context =
     (case front M I of
        None \<Rightarrow> {}
      | Some CI \<Rightarrow> core_violations CI context)"

theorem compile_invariant_preserves_violations:
  assumes COMPILE: "compile_invariant \<Sigma> M I = Some q"
      and CONTEXT: "graph_context = source_context"
  shows "query_violations q graph_context =
         ocl_violations M I source_context"
proof -
  obtain CI where FRONT: "front M I = Some CI"
      and Q: "q = lower_invariant \<Sigma> CI"
    using compile_success_is_lowered_front[OF COMPILE] by blast
  have "query_violations (lower_invariant \<Sigma> CI) graph_context =
        core_violations CI source_context"
    using lower_invariant_preserves_violations[OF CONTEXT] .
  with FRONT Q show ?thesis
    unfolding ocl_violations_def by simp
qed

theorem transformation_correct_pointwise:
  assumes "compile_invariant \<Sigma> M I = Some q"
      and "graph_context = source_context"
      and "i \<in> source_context"
  shows "i \<in> ocl_violations M I source_context \<longleftrightarrow>
         i \<in> query_violations q graph_context"
  using compile_invariant_preserves_violations[OF assms(1,2)] by blast

end

end
