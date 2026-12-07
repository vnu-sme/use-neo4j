theory TaggedOperators
  imports TaggedValues
begin

section \<open>Operators of the tagged realization under Cypher semantics\<close>

subsection \<open>Unary operators\<close>

fun unop_typed :: "ocl_unop \<Rightarrow> ocl_type \<Rightarrow> ocl_type \<Rightarrow> bool" where
  "unop_typed UNot S T = (S = OTBool \<and> T = OTBool)"
| "unop_typed UNeg S T = ((S = OTInt \<or> S = OTReal) \<and> T = S)"
| "unop_typed UIsUndefined S T = (T = OTBool)"
| "unop_typed USize S T = (is_collection_type S \<and> T = OTInt)"
| "unop_typed UIsEmpty S T = (is_collection_type S \<and> T = OTBool)"
| "unop_typed UNotEmpty S T = (is_collection_type S \<and> T = OTBool)"
| "unop_typed USum S T = ((S = OTSet OTInt \<or> S = OTBag OTInt) \<and> T = OTInt)"

lemma unop_typed_of_infer:
  assumes "infer_type M C \<Gamma> (OUnary op e) = Some T" "infer_type M C \<Gamma> e = Some S"
      and "supported_expr M C \<Gamma> (OUnary op e)"
  shows "unop_typed op S T"
  using assms by (cases op; cases S; simp split: ocl_type.splits if_splits)

fun int_of :: "sem_value \<Rightarrow> int" where
  "int_of (SInt i) = i"
| "int_of _ = 0"

lemma sum_int_values_ints:
  "(\<forall>x\<in>set xs. x = SUndefined \<or> (\<exists>i. x = SInt i)) \<Longrightarrow>
   sum_int_values xs =
     (if SUndefined \<in> set xs then None else Some (sum_list (map int_of xs)))"
  by (induction xs) (auto split: option.splits)

lemma sum_list_map_mset:
  fixes f :: "'a \<Rightarrow> 'b::comm_monoid_add"
  assumes "mset zs = mset xs"
  shows "sum_list (map f zs) = sum_list (map f xs)"
proof -
  have "sum_list (map f zs) = sum_mset (mset (map f zs))" by (rule sum_mset_sum_list[symmetric])
  also have "\<dots> = sum_mset (image_mset f (mset zs))" by simp
  also have "\<dots> = sum_mset (image_mset f (mset xs))" using assms by simp
  also have "\<dots> = sum_mset (mset (map f xs))" by simp
  also have "\<dots> = sum_list (map f xs)" by (rule sum_mset_sum_list)
  finally show ?thesis .
qed

lemma reduce_sum:
  assumes "list_all2 (Rv OTInt) zs ys" "SUndefined \<notin> set zs"
      and "\<And>acc v. f acc v =
             cx_eval \<omega> G ((''_si'', v) # (''_acc'', acc) # \<sigma>)
               (XBin XAdd (XVar ''_acc'') (XProp (XVar ''_si'') kVal))"
  shows "cy_reduce f (CVInt a) ys = Some (CVInt (a + sum_list (map int_of zs)))"
  using assms(1,2)
proof (induction arbitrary: a rule: list_all2_induct)
  case Nil then show ?case by simp
next
  case (Cons z zs y ys)
  then obtain i where "z = SInt i" "y = valS OTInt (CVInt i)" using Rv_int by fastforce
  then show ?case using Cons by (simp add: assms(3) cy_arith_def algebra_simps)
qed

lemma guarded_Rv:
  assumes G: "cx_eval \<omega> G \<sigma> g = Some (CVBool (v = SUndefined))"
      and P: "v \<noteq> SUndefined \<Longrightarrow> \<exists>p. cx_eval \<omega> G \<sigma> pe = Some p \<and> spay T v = Some p"
      and S: "\<not> is_collection_type T"
  shows "\<exists>c. cx_eval \<omega> G \<sigma> (guarded g T pe) = Some c \<and> Rv T v c"
proof (cases "v = SUndefined")
  case True then show ?thesis using G S by (simp add: eval_guarded)
next
  case False
  then obtain p where "cx_eval \<omega> G \<sigma> pe = Some p" "spay T v = Some p" using P by blast
  then show ?thesis using G S False by (simp add: eval_guarded Rv_valS)
qed

lemma items_of_coll:
  assumes "Rv S v c" "is_collection_type S" "v = SCollection xs"
  shows "\<exists>ys zs. c = valC S ys False \<and> mset zs = mset xs \<and> list_all2 (Rv (elem_type S)) zs ys"
  using Rv_coll[OF assms(1,2)] assms(3) by auto

lemma Rv_coll_cases:
  assumes "Rv S v c" "is_collection_type S"
  obtains (U) "v = SUndefined" "c = valC S [] True"
        | (C) xs ys zs where "v = SCollection xs" "c = valC S ys False"
              "mset zs = mset xs" "list_all2 (Rv (elem_type S)) zs ys"
  using Rv_coll[OF assms] by blast

lemma unop_not:
  assumes U: "map_of \<sigma> ''_u'' = Some c" and RV: "Rv OTBool v c"
  shows "\<exists>c'. cx_eval \<omega> G \<sigma> (tr_unary UNot S (XVar ''_u'')) = Some c' \<and> Rv OTBool (sem_unary UNot v) c'"
  using Rv_bool[OF RV]
proof (elim disjE exE conjE)
  assume "v = SUndefined" "c = valBotS OTBool"
  then show ?thesis using U by (simp add: guarded_def isB_def valBotS_def)
next
  fix b assume "v = SBool b" "c = valS OTBool (CVBool b)"
  then show ?thesis using U by (simp add: guarded_def isB_def pay_def valS_def)
qed

lemma unop_neg:
  assumes U: "map_of \<sigma> ''_u'' = Some c" and RV: "Rv S v c" and ST: "S = OTInt \<or> S = OTReal"
  shows "\<exists>c'. cx_eval \<omega> G \<sigma> (tr_unary UNeg S (XVar ''_u'')) = Some c' \<and> Rv S (sem_unary UNeg v) c'"
  using ST
proof
  assume S: "S = OTInt"
  from Rv_int[OF RV[unfolded S]] show ?thesis
  proof (elim disjE exE conjE)
    assume "v = SUndefined" "c = valBotS OTInt"
    then show ?thesis using U S by (simp add: guarded_def isB_def valBotS_def)
  next
    fix i assume "v = SInt i" "c = valS OTInt (CVInt i)"
    then show ?thesis using U S by (simp add: guarded_def isB_def pay_def valS_def)
  qed
next
  assume S: "S = OTReal"
  from Rv_real[OF RV[unfolded S]] show ?thesis
  proof (elim disjE exE conjE)
    assume "v = SUndefined" "c = valBotS OTReal"
    then show ?thesis using U S by (simp add: guarded_def isB_def valBotS_def)
  next
    fix r assume "v = SReal r" "c = valS OTReal (CVFloat r)"
    then show ?thesis using U S by (simp add: guarded_def isB_def pay_def valS_def)
  next
    fix i assume "v = SInt i" "c = valS OTReal (CVFloat (of_int i))"
    then show ?thesis using U S by (simp add: guarded_def isB_def pay_def valS_def)
  qed
qed


lemma unop_isundef:
  assumes U: "map_of \<sigma> ''_u'' = Some c" and RV: "Rv S v c"
  shows "\<exists>c'. cx_eval \<omega> G \<sigma> (tr_unary UIsUndefined S (XVar ''_u'')) = Some c' \<and>
              Rv OTBool (sem_unary UIsUndefined v) c'"
  using U Rv_flag[OF RV, of G] by (simp add: isB_def)

lemma unop_size_like:
  assumes U: "map_of \<sigma> ''_u'' = Some c" and RV: "Rv S v c" and C: "is_collection_type S"
      and OP: "op \<in> {USize, UIsEmpty, UNotEmpty}"
  shows "\<exists>c'. cx_eval \<omega> G \<sigma> (tr_unary op S (XVar ''_u'')) = Some c' \<and>
              Rv (if op = USize then OTInt else OTBool) (sem_unary op v) c'"
  using RV C
proof (cases rule: Rv_coll_cases)
  case U': U
  then show ?thesis using U OP by (auto simp: guarded_def isB_def valC_def)
next
  case (C xs ys zs)
  then have L: "length ys = length xs" using Rl_length by blast
  then have E: "(ys = []) = (xs = [])" by auto
  show ?thesis using U OP C L E
    by (auto simp: guarded_def isB_def valC_def itemsX_def cy_order_def)
qed


lemma unop_sum:
  assumes U: "map_of \<sigma> ''_u'' = Some c" and RV: "Rv S v c"
      and ST: "S = OTSet OTInt \<or> S = OTBag OTInt"
  shows "\<exists>c'. cx_eval \<omega> G \<sigma> (tr_unary USum S (XVar ''_u'')) = Some c' \<and>
              Rv OTInt (sem_unary USum v) c'"
proof -
  have CS: "is_collection_type S" "elem_type S = OTInt" using ST by auto
  show ?thesis
    using RV CS(1)
  proof (cases rule: Rv_coll_cases)
    case U': U
    then show ?thesis using U CS
      by (simp add: guarded_def isB_def itemsX_def valC_def cy_any_def cy_preds_def cy_or_def)
  next
    case (C xs ys zs)
    then have RL: "list_all2 (Rv OTInt) zs ys" using CS by simp
    have SETS: "set zs = set xs" using C(3) by (rule Rl_set)
    have INTS: "\<forall>x\<in>set xs. x = SUndefined \<or> (\<exists>i. x = SInt i)"
    proof
      fix x assume "x \<in> set xs"
      then have X: "x \<in> set zs" using SETS by simp
      obtain y where "Rv OTInt x y" using list_all2_left_ex[OF RL X] by (elim exE)
      then show "x = SUndefined \<or> (\<exists>i. x = SInt i)" using Rv_int by blast
    qed
    have P: "list_all2 (\<lambda>z y. cx_eval \<omega> G ((''_si'', y) # \<sigma>)
               (XBin XEq (XProp (XVar ''_si'') kBot) (XBool True)) =
             Some (CVBool (z = SUndefined))) zs ys"
      using RL
    proof (rule list_all2_mono)
      fix z y assume "Rv OTInt z y"
      then have "cy_get G y kBot = Some (CVBool (z = SUndefined))" by (rule Rv_flag)
      then show "cx_eval \<omega> G ((''_si'', y) # \<sigma>)
               (XBin XEq (XProp (XVar ''_si'') kBot) (XBool True)) =
             Some (CVBool (z = SUndefined))" by simp
    qed
    have ANYB: "cx_eval \<omega> G \<sigma>
        (XAny ''_si'' (itemsX (XVar ''_u'')) (XBin XEq (XProp (XVar ''_si'') kBot) (XBool True))) =
        Some (CVBool (\<exists>z\<in>set zs. z = SUndefined))"
      using U C(2) cy_any_rel[OF P] by (simp add: itemsX_def valC_def)
    have ISB: "cx_eval \<omega> G \<sigma> (isB (XVar ''_u'')) = Some (CVBool False)"
      using U C(2) by (simp add: isB_def valC_def)
    show ?thesis
    proof (cases "SUndefined \<in> set xs")
      case True
      then have "\<exists>z\<in>set zs. z = SUndefined" using SETS by auto
      moreover have "sum_int_values xs = None" using sum_int_values_ints[OF INTS] True by simp
      ultimately show ?thesis
        using C(1) ANYB ISB by (simp add: guarded_def cy_or_def)
    next
      case False
      then have NZ: "SUndefined \<notin> set zs" using SETS by auto
      have RED: "cy_reduce (\<lambda>acc w. cx_eval \<omega> G ((''_si'', w) # (''_acc'', acc) # \<sigma>)
                  (XBin XAdd (XVar ''_acc'') (XProp (XVar ''_si'') kVal))) (CVInt 0) ys =
                 Some (CVInt (sum_list (map int_of zs)))"
        by (rule reduce_sum[OF RL NZ, where a=0, simplified]) simp
      have "sum_int_values xs = Some (sum_list (map int_of xs))"
        using sum_int_values_ints[OF INTS] False by simp
      moreover have "sum_list (map int_of zs) = sum_list (map int_of xs)"
        using C(3) by (rule sum_list_map_mset)
      moreover have "\<not> (\<exists>z\<in>set zs. z = SUndefined)" using NZ by auto
      ultimately show ?thesis
        using U C(1,2) ANYB ISB RED
        by (simp add: guarded_def cy_or_def itemsX_def valC_def valS_def)
    qed
  qed
qed



subsection \<open>Binary operators\<close>

text \<open>The operands are bound to _l and _r (bindPair).\<close>

definition binop_env :: "cy_env \<Rightarrow> cy_val \<Rightarrow> cy_val \<Rightarrow> bool" where
  "binop_env \<sigma> cl cr \<longleftrightarrow> map_of \<sigma> ''_l'' = Some cl \<and> map_of \<sigma> ''_r'' = Some cr"

lemma binop_bool:
  assumes E: "binop_env \<sigma> cl cr" and RL: "Rv OTBool a cl" and RR: "Rv OTBool b cr"
      and OP: "op \<in> {BAnd, BOr, BXor, BImplies}"
  shows "\<exists>c. cx_eval \<omega> G \<sigma> (tr_binop op ta tb) = Some c \<and> Rv OTBool (sem_binary op a b) c"
  using Rv_bool[OF RL] Rv_bool[OF RR] E OP
  by (elim disjE exE conjE)
     (auto simp: binop_env_def guarded_def isB_def pay_def defB_def anyB_def valS_def valBotS_def
                 cy_and_def cy_or_def cy_xor_def)


lemma Rv_num:
  assumes "Rv t v c" "is_numeric_type t" "v \<noteq> SUndefined"
  shows "\<exists>x. sem_as_real v = Some x \<and> cy_num (pval t v) = Some x"
  using assms by (cases t; cases v; simp add: pval_def)

fun cmp_code :: "ocl_binop \<Rightarrow> cy_cmp" where
  "cmp_code BLt = CLt" | "cmp_code BLe = CLe" | "cmp_code BGt = CGt" | "cmp_code BGe = CGe"
| "cmp_code _ = CLt"

lemma tr_binop_cmp:
  "op \<in> {BLt, BLe, BGt, BGe} \<Longrightarrow>
   \<exists>x. tr_binop op ta tb = guarded (anyB L R) OTBool (XBin x (pay L) (pay R)) \<and>
       (\<forall>p q. cy_binop x p q = cy_order (cmp_code op) p q)"
  by auto

lemma sem_cmp_num:
  assumes "op \<in> {BLt, BLe, BGt, BGe}" "sem_as_real a = Some x" "sem_as_real b = Some y"
  shows "sem_binary op a b = SBool (cmp_real (cmp_code op) x y)"
  using assms by (cases a; cases b) (auto simp: sem_compare_def sem_num_compare_def)

lemma sem_cmp_str:
  assumes "op \<in> {BLt, BLe, BGt, BGe}"
  shows "sem_binary op (SString x) (SString y) = SBool (cmp_str (cmp_code op) x y)"
  using assms cmp_str_ocl[of x y] by (auto simp: sem_compare_def)

lemma sem_cmp_undef:
  assumes "op \<in> {BLt, BLe, BGt, BGe}" "a = SUndefined \<or> b = SUndefined"
  shows "sem_binary op a b = SUndefined"
  using assms by (cases a; cases b) (auto simp: sem_compare_def sem_num_compare_def)

lemma cy_order_num:
  "cy_num p = Some x \<Longrightarrow> cy_num q = Some y \<Longrightarrow> cy_order c p q = Some (CVBool (cmp_real c x y))"
  by (cases p; cases q) (auto simp: cy_order_def)

lemma binop_cmp:
  assumes E: "binop_env \<sigma> cl cr" and RL: "Rv ta a cl" and RR: "Rv tb b cr"
      and OP: "op \<in> {BLt, BLe, BGt, BGe}"
      and TY: "(ta = OTString \<and> tb = OTString) \<or> (is_numeric_type ta \<and> is_numeric_type tb)"
  shows "\<exists>c. cx_eval \<omega> G \<sigma> (tr_binop op ta' tb') = Some c \<and> Rv OTBool (sem_binary op a b) c"
proof -
  obtain x where TR: "tr_binop op ta' tb' = guarded (anyB L R) OTBool (XBin x (pay L) (pay R))"
      and X: "\<forall>p q. cy_binop x p q = cy_order (cmp_code op) p q"
    using tr_binop_cmp[OF OP] by blast
  have SA: "\<not> is_collection_type ta" "\<not> is_collection_type tb"
    using TY by (cases ta; cases tb; auto)+
  have EL: "cx_eval \<omega> G \<sigma> L = Some cl" "cx_eval \<omega> G \<sigma> R = Some cr"
    using E by (simp_all add: binop_env_def)
  have GU: "cx_eval \<omega> G \<sigma> (anyB L R) = Some (CVBool (a = SUndefined \<or> b = SUndefined))"
    using eval_isB_Rv[OF EL(1) RL] eval_isB_Rv[OF EL(2) RR] by (simp add: anyB_def cy_or_def)
  have UD: "(sem_binary op a b = SUndefined) = (a = SUndefined \<or> b = SUndefined)"
  proof
    assume "sem_binary op a b = SUndefined"
    show "a = SUndefined \<or> b = SUndefined"
    proof (rule ccontr)
      assume N: "\<not> (a = SUndefined \<or> b = SUndefined)"
      from TY show False
      proof
        assume "ta = OTString \<and> tb = OTString"
        then obtain s1 s2 where "a = SString s1" "b = SString s2"
          using Rv_string RL RR N by fastforce
        then show False using sem_cmp_str[OF OP] \<open>sem_binary op a b = SUndefined\<close> by simp
      next
        assume "is_numeric_type ta \<and> is_numeric_type tb"
        then obtain x1 x2 where "sem_as_real a = Some x1" "sem_as_real b = Some x2"
          using Rv_num[OF RL _] Rv_num[OF RR _] N by blast
        then show False using sem_cmp_num[OF OP] \<open>sem_binary op a b = SUndefined\<close> by simp
      qed
    qed
  qed (use sem_cmp_undef[OF OP] in auto)
  have PAY: "\<not> (a = SUndefined \<or> b = SUndefined) \<Longrightarrow>
             \<exists>p. cx_eval \<omega> G \<sigma> (XBin x (pay L) (pay R)) = Some p \<and>
                 spay OTBool (sem_binary op a b) = Some p"
  proof -
    assume N: "\<not> (a = SUndefined \<or> b = SUndefined)"
    have PL: "cx_eval \<omega> G \<sigma> (pay L) = Some (pval ta a)" using eval_pay_Rv[OF EL(1) RL SA(1)] .
    have PR: "cx_eval \<omega> G \<sigma> (pay R) = Some (pval tb b)" using eval_pay_Rv[OF EL(2) RR SA(2)] .
    from TY show ?thesis
    proof
      assume T: "ta = OTString \<and> tb = OTString"
      then obtain s1 s2 where "a = SString s1" "b = SString s2"
        using Rv_string RL RR N by fastforce
      then show ?thesis using PL PR X T sem_cmp_str[OF OP]
        by (cases "cmp_code op") (auto simp: pval_def cy_order_def)
    next
      assume T: "is_numeric_type ta \<and> is_numeric_type tb"
      obtain x1 where A: "sem_as_real a = Some x1" "cy_num (pval ta a) = Some x1"
        using Rv_num[OF RL] T N by blast
      obtain x2 where B: "sem_as_real b = Some x2" "cy_num (pval tb b) = Some x2"
        using Rv_num[OF RR] T N by blast
      have "spay OTBool (sem_binary op a b) = Some (CVBool (cmp_real (cmp_code op) x1 x2))"
        using sem_cmp_num[OF OP A(1) B(1)] by simp
      then show ?thesis using PL PR X A(2) B(2)
        by (simp add: cy_order_num)
    qed
  qed
  show ?thesis
    unfolding TR
    by (rule guarded_Rv) (use GU UD PAY in auto)
qed


lemma numeric_not_coll: "is_numeric_type t \<Longrightarrow> \<not> is_collection_type t"
  by (cases t) simp_all

lemma numeric_cases: "is_numeric_type t \<Longrightarrow> t = OTInt \<or> t = OTReal"
  by (cases t) simp_all

lemma Rv_num_cases:
  assumes "Rv t v c" "is_numeric_type t" "v \<noteq> SUndefined"
  shows "(\<exists>i. v = SInt i \<and> pval t v = (if t = OTInt then CVInt i else CVFloat (of_int i))) \<or>
         (\<exists>r. v = SReal r \<and> t = OTReal \<and> pval t v = CVFloat r)"
  using assms by (cases t; cases v; simp add: pval_def)

fun arith_code :: "ocl_binop \<Rightarrow> cy_arith" where
  "arith_code BAdd = AAdd" | "arith_code BSub = ASub" | "arith_code BMul = AMul"
| "arith_code _ = AAdd"

lemma tr_binop_arith:
  "op \<in> {BAdd, BSub, BMul} \<Longrightarrow>
   \<exists>x. tr_binop op ta tb = guarded (anyB L R) (num_join ta tb) (XBin x (pay L) (pay R)) \<and>
       (\<forall>p q. cy_binop x p q = cy_arith (arith_code op) p q)"
  by auto

lemma sem_arith:
  "op \<in> {BAdd, BSub, BMul} \<Longrightarrow>
   sem_binary op a b = sem_num_arith (arith_int (arith_code op)) (arith_real (arith_code op)) a b"
  by (auto simp: sem_num_arith_def split: sem_value.splits option.splits)

lemma arith_real_of_int:
  "arith_real c (of_int x) (of_int y) = of_int (arith_int c x y)"
  by (cases c) simp_all

lemma binop_arith:
  assumes E: "binop_env \<sigma> cl cr" and RL: "Rv ta a cl" and RR: "Rv tb b cr"
      and OP: "op \<in> {BAdd, BSub, BMul}"
      and TY: "is_numeric_type ta" "is_numeric_type tb"
  shows "\<exists>c. cx_eval \<omega> G \<sigma> (tr_binop op ta tb) = Some c \<and>
             Rv (num_join ta tb) (sem_binary op a b) c"
proof -
  obtain x where TR: "tr_binop op ta tb = guarded (anyB L R) (num_join ta tb) (XBin x (pay L) (pay R))"
      and X: "\<forall>p q. cy_binop x p q = cy_arith (arith_code op) p q"
    using tr_binop_arith[OF OP] by blast
  have SA: "\<not> is_collection_type ta" "\<not> is_collection_type tb"
    using TY by (simp_all add: numeric_not_coll)
  have NJ: "\<not> is_collection_type (num_join ta tb)" using TY by (auto simp: num_join_def numeric_not_coll)
  have EL: "cx_eval \<omega> G \<sigma> L = Some cl" "cx_eval \<omega> G \<sigma> R = Some cr"
    using E by (simp_all add: binop_env_def)
  have GU: "cx_eval \<omega> G \<sigma> (anyB L R) = Some (CVBool (a = SUndefined \<or> b = SUndefined))"
    using eval_isB_Rv[OF EL(1) RL] eval_isB_Rv[OF EL(2) RR] by (simp add: anyB_def cy_or_def)
  have PL: "cx_eval \<omega> G \<sigma> (pay L) = Some (pval ta a)" using eval_pay_Rv[OF EL(1) RL SA(1)] .
  have PR: "cx_eval \<omega> G \<sigma> (pay R) = Some (pval tb b)" using eval_pay_Rv[OF EL(2) RR SA(2)] .
  have DEF: "\<not> (a = SUndefined \<or> b = SUndefined) \<Longrightarrow>
             sem_binary op a b \<noteq> SUndefined \<and>
             (\<exists>p. cx_eval \<omega> G \<sigma> (XBin x (pay L) (pay R)) = Some p \<and>
                  spay (num_join ta tb) (sem_binary op a b) = Some p)"
  proof -
    assume N: "\<not> (a = SUndefined \<or> b = SUndefined)"
    have A: "(\<exists>i. a = SInt i \<and> pval ta a = (if ta = OTInt then CVInt i else CVFloat (of_int i))) \<or>
             (\<exists>r. a = SReal r \<and> ta = OTReal \<and> pval ta a = CVFloat r)"
      using Rv_num_cases[OF RL TY(1)] N by blast
    have B: "(\<exists>i. b = SInt i \<and> pval tb b = (if tb = OTInt then CVInt i else CVFloat (of_int i))) \<or>
             (\<exists>r. b = SReal r \<and> tb = OTReal \<and> pval tb b = CVFloat r)"
      using Rv_num_cases[OF RR TY(2)] N by blast
    have TT: "ta = OTInt \<or> ta = OTReal" "tb = OTInt \<or> tb = OTReal"
      using TY by (simp_all add: numeric_cases)
    show ?thesis
      using A B TT PL PR X
      by (elim disjE exE conjE)
         (simp_all add: sem_arith[OF OP] sem_num_arith_def cy_arith_def num_join_def
                        arith_real_of_int)
  qed
  have UDF: "a = SUndefined \<or> b = SUndefined \<Longrightarrow> sem_binary op a b = SUndefined"
    by (auto simp: sem_arith[OF OP] sem_num_arith_def split: sem_value.splits)
  show ?thesis
    unfolding TR
  proof (rule guarded_Rv[OF _ _ NJ])
    show "cx_eval \<omega> G \<sigma> (anyB L R) = Some (CVBool (sem_binary op a b = SUndefined))"
      using GU DEF UDF by (cases "a = SUndefined \<or> b = SUndefined") auto
  qed (use DEF UDF in blast)
qed


lemma binop_intdiv:
  assumes E: "binop_env \<sigma> cl cr" and RL: "Rv OTInt a cl" and RR: "Rv OTInt b cr"
      and OP: "op \<in> {BIntDiv, BIntMod}"
  shows "\<exists>c. cx_eval \<omega> G \<sigma> (tr_binop op ta tb) = Some c \<and> Rv OTInt (sem_binary op a b) c"
  using Rv_int[OF RL] Rv_int[OF RR] E OP
  by (elim disjE exE conjE)
     (auto simp: binop_env_def guarded_def isB_def pay_def divGuard_def divisor_def valS_def
                 valBotS_def cy_or_def cy_div_def cy_mod_def cy_int_div_ocl cy_int_mod_ocl)


lemma eqS_correct:
  assumes E: "binop_env \<sigma> cl cr" and RL: "Rv t a cl" and RR: "Rv t b cr"
      and SC: "\<not> is_collection_type t"
  shows "cx_eval \<omega> G \<sigma> (eqS neg) = Some (valS OTBool (CVBool (sem_equal a b \<noteq> neg)))"
proof -
  have EL: "cx_eval \<omega> G \<sigma> L = Some cl" "cx_eval \<omega> G \<sigma> R = Some cr"
    using E by (simp_all add: binop_env_def)
  have BL: "cx_eval \<omega> G \<sigma> (isB L) = Some (CVBool (a = SUndefined))" using eval_isB_Rv[OF EL(1) RL] .
  have BR: "cx_eval \<omega> G \<sigma> (isB R) = Some (CVBool (b = SUndefined))" using eval_isB_Rv[OF EL(2) RR] .
  have AE: "cx_eval \<omega> G \<sigma> (atomicEq L R) = Some (CVBool (sem_equal a b))"
    using atomicEq_correct[OF EL RL RR SC] .
  show ?thesis
    using BL BR AE
    by (cases "a = SUndefined"; cases "b = SUndefined")
       (auto simp: eqS_def cy_and_def cy_xor_def valS_def sem_equal_def split: sem_value.splits)
qed



subsection \<open>Membership, counting and collection equality\<close>

lemma atomicEq_items:
  assumes X: "map_of \<sigma> x = Some cs" "x \<noteq> ''_cand''" and RB: "Rv t b cs"
      and RL: "list_all2 (Rv t) zs ys" and SC: "\<not> is_collection_type t"
  shows "list_all2 (\<lambda>z y. cx_eval \<omega> G ((''_cand'', y) # \<sigma>) (atomicEq (XVar ''_cand'') (XVar x)) =
                          Some (CVBool (sem_equal z b))) zs ys"
  using RL
proof (rule list_all2_mono)
  fix z y assume "Rv t z y"
  then show "cx_eval \<omega> G ((''_cand'', y) # \<sigma>) (atomicEq (XVar ''_cand'') (XVar x)) =
             Some (CVBool (sem_equal z b))"
    using atomicEq_correct[of \<omega> G "(''_cand'', y) # \<sigma>" "XVar ''_cand''" y "XVar x" cs t z b] X RB SC
    by simp
qed

lemma containsA_correct:
  assumes I: "cx_eval \<omega> G \<sigma> its = Some (CVList ys)"
      and X: "map_of \<sigma> x = Some cs" "x \<noteq> ''_cand''" and RB: "Rv t b cs"
      and RL: "list_all2 (Rv t) zs ys" and SC: "\<not> is_collection_type t"
  shows "cx_eval \<omega> G \<sigma> (containsA its (XVar x)) = Some (CVBool (\<exists>z\<in>set zs. sem_equal z b))"
  using cy_any_rel[OF atomicEq_items[OF X RB RL SC]] I by (simp add: containsA_def)

lemma countA_correct:
  assumes I: "cx_eval \<omega> G \<sigma> its = Some (CVList ys)"
      and X: "map_of \<sigma> x = Some cs" "x \<noteq> ''_cand''" and RB: "Rv t b cs"
      and RL: "list_all2 (Rv t) zs ys" and SC: "\<not> is_collection_type t"
  shows "cx_eval \<omega> G \<sigma> (countA its (XVar x)) =
         Some (CVInt (int (length (filter (\<lambda>z. sem_equal z b) zs))))"
proof -
  have P: "list_all2 (\<lambda>z y. cx_eval \<omega> G ((''_cand'', y) # \<sigma>) (atomicEq (XVar ''_cand'') (XVar x)) =
                          Some (CVBool (sem_equal z b)) \<and>
                          (sem_equal z b \<longrightarrow> (\<exists>r. cx_eval \<omega> G ((''_cand'', y) # \<sigma>) (XVar ''_cand'') = Some r
                                                    \<and> True))) zs ys"
    using atomicEq_items[OF X RB RL SC] by (rule list_all2_mono) simp
  obtain rs where "cy_comp (\<lambda>v. cx_eval \<omega> G ((''_cand'', v) # \<sigma>) (atomicEq (XVar ''_cand'') (XVar x)))
                     (\<lambda>v. cx_eval \<omega> G ((''_cand'', v) # \<sigma>) (XVar ''_cand'')) ys = Some rs"
                  "list_all2 (\<lambda>_ _. True) (filter (\<lambda>z. sem_equal z b) zs) rs"
    using cy_comp_rel[OF P] by blast
  then show ?thesis using I by (simp add: countA_def list_all2_lengthD)
qed

lemma sem_occ_perm:
  assumes "mset zs = mset xs"
  shows "length (filter P zs) = length (filter P xs)"
proof -
  have "mset (filter P zs) = mset (filter P xs)" using assms by simp
  then have "size (mset (filter P zs)) = size (mset (filter P xs))" by (rule arg_cong)
  then show ?thesis by (simp only: size_mset)
qed

lemma len_filter_pos: "(0 < length (filter P xs)) = (\<exists>x\<in>set xs. P x)"
  by (induction xs) auto

lemma binop_member:
  assumes E: "binop_env \<sigma> cl cr" and RL: "Rv ta a cl" and RR: "Rv t b cr"
      and TA: "collection_element_type ta = Some t" and OP: "op \<in> {BCount, BIncludes, BExcludes}"
      and SC: "\<not> is_collection_type t"
  shows "\<exists>c. cx_eval \<omega> G \<sigma> (tr_binop op ta tb) = Some c \<and>
             Rv (if op = BCount then OTInt else OTBool) (sem_binary op a b) c"
proof -
  have CT: "is_collection_type ta" "elem_type ta = t" using TA by (cases ta; simp)+
  have EL: "cx_eval \<omega> G \<sigma> L = Some cl" "cx_eval \<omega> G \<sigma> R = Some cr"
    using E by (simp_all add: binop_env_def)
  show ?thesis
    using RL CT(1)
  proof (cases rule: Rv_coll_cases)
    case U
    then show ?thesis using EL OP by (auto simp: isB_def valC_def valS_def)
  next
    case (C xs ys zs)
    have I: "cx_eval \<omega> G \<sigma> (itemsX L) = Some (CVList ys)" using EL C(2) by (simp add: itemsX_def)
    have B: "cx_eval \<omega> G \<sigma> (isB L) = Some (CVBool False)" using EL C(2) by (simp add: isB_def)
    have RZ: "list_all2 (Rv t) zs ys" using C(4) CT(2) by simp
    have MR: "map_of \<sigma> ''_r'' = Some cr" using E by (simp add: binop_env_def)
    have CNT: "cx_eval \<omega> G \<sigma> (countA (itemsX L) R) =
               Some (CVInt (int (sem_occurrences xs b)))"
      using countA_correct[OF I MR _ RR RZ SC] sem_occ_perm[OF C(3)]
      by (simp add: sem_occurrences_def)
    have CON: "cx_eval \<omega> G \<sigma> (containsA (itemsX L) R) = Some (CVBool (0 < sem_occurrences xs b))"
      using containsA_correct[OF I MR _ RR RZ SC] Rl_set[OF C(3)]
      by (simp add: sem_occurrences_def len_filter_pos del: length_greater_0_conv)
    show ?thesis using OP B CNT CON C(1)
      by (auto simp: valS_def)
  qed
qed


lemma Rv_coll_elem:
  assumes "Rv S v c" "is_collection_type S" "v \<noteq> SUndefined"
  shows "\<not> is_collection_type (elem_type S)"
  using assms by (cases S; cases v) simp_all

lemma Rv_set_distinct:
  assumes "Rv (OTSet t) (SCollection xs) c"
  shows "distinct xs"
  using assms by simp

lemma sem_equal_plain:
  "(\<forall>r. v \<noteq> SReal r) \<Longrightarrow> (\<forall>r. w \<noteq> SReal r) \<Longrightarrow> (\<forall>xs. v \<noteq> SCollection xs) \<Longrightarrow>
   sem_equal v w = (v = w)"
  by (cases v; cases w) (auto simp: sem_equal_def)

lemma Rv_plain:
  "Rv t z y \<Longrightarrow> t \<noteq> OTReal \<Longrightarrow> \<not> is_collection_type t \<Longrightarrow>
   (\<forall>r. z \<noteq> SReal r) \<and> (\<forall>xs. z \<noteq> SCollection xs)"
  by (cases t; cases z) auto

lemma plain_list:
  assumes "list_all2 (Rv t) zs ys" "t \<noteq> OTReal" "\<not> is_collection_type t"
  shows "\<forall>z\<in>set zs. (\<forall>r. z \<noteq> SReal r) \<and> (\<forall>xs. z \<noteq> SCollection xs)"
proof
  fix z assume Z: "z \<in> set zs"
  obtain y where "Rv t z y" using list_all2_left_ex[OF assms(1) Z] by (elim exE)
  then show "(\<forall>r. z \<noteq> SReal r) \<and> (\<forall>xs. z \<noteq> SCollection xs)" using Rv_plain assms(2,3) by blast
qed

lemma count_list_distinct: "distinct xs \<Longrightarrow> count_list xs v = (if v \<in> set xs then 1 else 0)"
  by (induction xs) auto

lemma set_eq_counts:
  "distinct xs \<Longrightarrow> distinct ys \<Longrightarrow> (\<forall>v. count_list xs v = count_list ys v) = (set xs = set ys)"
  by (auto simp: count_list_distinct split: if_splits)

lemma length_filter_eq_count: "length (filter (\<lambda>x. x = z) zs) = count_list zs z"
  by (induction zs) auto

lemma bag_eq_counts:
  assumes "length xs = length ys"
  shows "(\<forall>m\<in>set xs. count_list xs m = count_list ys m) = (\<forall>v. count_list xs v = count_list ys v)"
proof
  assume H: "\<forall>m\<in>set xs. count_list xs m = count_list ys m"
  have SUB: "mset xs \<subseteq># mset ys"
  proof (rule mset_subset_eqI)
    fix v show "count (mset xs) v \<le> count (mset ys) v"
      using H by (cases "v \<in> set xs") (simp_all add: count_mset count_list_0_iff)
  qed
  have "mset xs = mset ys"
  proof (rule ccontr)
    assume "mset xs \<noteq> mset ys"
    then have "mset xs \<subset># mset ys" using SUB by (simp add: subset_mset.le_neq_trans)
    then have "size (mset xs) < size (mset ys)" by (rule mset_subset_size)
    then show False using assms by simp
  qed
  then show "\<forall>v. count_list xs v = count_list ys v" by (metis count_mset)
qed simp

lemma counts_length:
  assumes "\<forall>v. count_list xs v = count_list ys v"
  shows "length xs = length ys"
proof -
  have "mset xs = mset ys" by (rule multiset_eqI) (simp add: count_mset assms)
  then have "size (mset xs) = size (mset ys)" by (rule arg_cong)
  then show ?thesis by (simp only: size_mset)
qed

lemma collEq_correct:
  assumes E: "binop_env \<sigma> cl cr"
      and RA: "Rv T (SCollection xs1) cl" and RB: "Rv T (SCollection xs2) cr"
      and CT: "is_collection_type T" and NR: "elem_type T \<noteq> OTReal"
  shows "cx_eval \<omega> G \<sigma> (collEq T) = Some (CVBool (sem_equal (SCollection xs1) (SCollection xs2)))"
proof -
  let ?t = "elem_type T"
  obtain ys1 zs1 where A: "cl = valC T ys1 False" "mset zs1 = mset xs1" "list_all2 (Rv ?t) zs1 ys1"
    using items_of_coll[OF RA CT refl] by (elim exE conjE)
  obtain ys2 zs2 where B: "cr = valC T ys2 False" "mset zs2 = mset xs2" "list_all2 (Rv ?t) zs2 ys2"
    using items_of_coll[OF RB CT refl] by (elim exE conjE)
  have SC: "\<not> is_collection_type ?t" using Rv_coll_elem[OF RA CT] by simp
  have P1: "\<forall>z\<in>set zs1. (\<forall>r. z \<noteq> SReal r) \<and> (\<forall>xs. z \<noteq> SCollection xs)"
    using plain_list[OF A(3) NR SC] .
  have P2: "\<forall>z\<in>set zs2. (\<forall>r. z \<noteq> SReal r) \<and> (\<forall>xs. z \<noteq> SCollection xs)"
    using plain_list[OF B(3) NR SC] .
  have MV: "map_of \<sigma> ''_l'' = Some cl" "map_of \<sigma> ''_r'' = Some cr" using E by (simp_all add: binop_env_def)
  have S1: "set zs1 = set xs1" "set zs2 = set xs2" using Rl_set[OF A(2)] Rl_set[OF B(2)] by blast+
  have SEQ: "sem_equal (SCollection xs1) (SCollection xs2) = (\<forall>v. count_list xs1 v = count_list xs2 v)"
    by (simp add: sem_equal_def)
  show ?thesis
  proof (cases T)
    case (OTSet t)
    have D: "distinct xs1" "distinct xs2"
      using Rv_set_distinct RA RB unfolding OTSet by blast+
    have IN1: "\<And>y z. Rv ?t z y \<Longrightarrow> z \<in> set zs1 \<Longrightarrow>
       cx_eval \<omega> G ((''_rm'', y) # \<sigma>) (containsA (itemsX L) (XVar ''_rm'')) = Some (CVBool (z \<in> set zs1))"
    proof -
      fix y z assume RZ: "Rv ?t z y" and Z: "z \<in> set zs1"
      have "cx_eval \<omega> G ((''_rm'', y) # \<sigma>) (containsA (itemsX L) (XVar ''_rm'')) =
            Some (CVBool (\<exists>z'\<in>set zs1. sem_equal z' z))"
        by (rule containsA_correct[OF _ _ _ RZ A(3) SC]) (use MV A(1) in \<open>simp_all add: itemsX_def\<close>)
      moreover have "(\<exists>z'\<in>set zs1. sem_equal z' z) = (z \<in> set zs1)"
        using P1 Z by (auto simp: sem_equal_plain)
      ultimately show "?thesis y z" by simp
    qed
    text \<open>The membership tests, in both directions.\<close>
    have ALL1: "list_all2 (\<lambda>z y. cx_eval \<omega> G ((''_lm'', y) # \<sigma>) (containsA (itemsX R) (XVar ''_lm'')) =
                     Some (CVBool (z \<in> set zs2))) zs1 ys1"
    proof -
      have "list_all2 (\<lambda>z y. Rv ?t z y \<and> z \<in> set zs1) zs1 ys1"
        using A(3) by (auto simp: list_all2_conv_all_nth)
      then show ?thesis
      proof (rule list_all2_mono)
        fix z y assume H: "Rv ?t z y \<and> z \<in> set zs1"
        have "cx_eval \<omega> G ((''_lm'', y) # \<sigma>) (containsA (itemsX R) (XVar ''_lm'')) =
              Some (CVBool (\<exists>z'\<in>set zs2. sem_equal z' z))"
          by (rule containsA_correct[OF _ _ _ _ B(3) SC]) (use MV B(1) H in \<open>auto simp: itemsX_def\<close>)
        moreover have "(\<exists>z'\<in>set zs2. sem_equal z' z) = (z \<in> set zs2)"
          using P2 P1 H by (auto simp: sem_equal_plain)
        ultimately show "cx_eval \<omega> G ((''_lm'', y) # \<sigma>) (containsA (itemsX R) (XVar ''_lm'')) =
                         Some (CVBool (z \<in> set zs2))" by simp
      qed
    qed
    have ALL2: "list_all2 (\<lambda>z y. cx_eval \<omega> G ((''_rm'', y) # \<sigma>) (containsA (itemsX L) (XVar ''_rm'')) =
                     Some (CVBool (z \<in> set zs1))) zs2 ys2"
    proof -
      have "list_all2 (\<lambda>z y. Rv ?t z y \<and> z \<in> set zs2) zs2 ys2"
        using B(3) by (auto simp: list_all2_conv_all_nth)
      then show ?thesis
      proof (rule list_all2_mono)
        fix z y assume H: "Rv ?t z y \<and> z \<in> set zs2"
        have "cx_eval \<omega> G ((''_rm'', y) # \<sigma>) (containsA (itemsX L) (XVar ''_rm'')) =
              Some (CVBool (\<exists>z'\<in>set zs1. sem_equal z' z))"
          by (rule containsA_correct[OF _ _ _ _ A(3) SC]) (use MV A(1) H in \<open>auto simp: itemsX_def\<close>)
        moreover have "(\<exists>z'\<in>set zs1. sem_equal z' z) = (z \<in> set zs1)"
          using P1 P2 H by (auto simp: sem_equal_plain)
        ultimately show "cx_eval \<omega> G ((''_rm'', y) # \<sigma>) (containsA (itemsX L) (XVar ''_rm'')) =
                         Some (CVBool (z \<in> set zs1))" by simp
      qed
    qed
    have "cx_eval \<omega> G \<sigma> (collEq T) =
          Some (CVBool ((\<forall>z\<in>set zs1. z \<in> set zs2) \<and> (\<forall>z\<in>set zs2. z \<in> set zs1)))"
      using cy_all_rel[OF ALL1] cy_all_rel[OF ALL2] MV A(1) B(1) OTSet
      by (simp add: collEq_def itemsX_def valC_def cy_and_def)
    moreover have "((\<forall>z\<in>set zs1. z \<in> set zs2) \<and> (\<forall>z\<in>set zs2. z \<in> set zs1)) = (set xs1 = set xs2)"
      using S1 by auto
    ultimately show ?thesis using SEQ set_eq_counts[OF D] by simp
  next
    case (OTBag t)
    have L12: "length ys1 = length xs1" "length ys2 = length xs2"
      using Rl_length[OF A(2,3)] Rl_length[OF B(2,3)] by simp_all
    have CNT: "list_all2 (\<lambda>z y. cx_eval \<omega> G ((''_bm'', y) # \<sigma>)
                  (XBin XEq (countA (itemsX L) (XVar ''_bm'')) (countA (itemsX R) (XVar ''_bm''))) =
                Some (CVBool (count_list xs1 z = count_list xs2 z))) zs1 ys1"
    proof -
      have "list_all2 (\<lambda>z y. Rv ?t z y \<and> z \<in> set zs1) zs1 ys1"
        using A(3) by (auto simp: list_all2_conv_all_nth)
      then show ?thesis
      proof (rule list_all2_mono)
        fix z y assume H: "Rv ?t z y \<and> z \<in> set zs1"
        have C1: "cx_eval \<omega> G ((''_bm'', y) # \<sigma>) (countA (itemsX L) (XVar ''_bm'')) =
              Some (CVInt (int (length (filter (\<lambda>z'. sem_equal z' z) zs1))))"
          by (rule countA_correct[OF _ _ _ _ A(3) SC]) (use MV A(1) H in \<open>auto simp: itemsX_def\<close>)
        have C2: "cx_eval \<omega> G ((''_bm'', y) # \<sigma>) (countA (itemsX R) (XVar ''_bm'')) =
              Some (CVInt (int (length (filter (\<lambda>z'. sem_equal z' z) zs2))))"
          by (rule countA_correct[OF _ _ _ _ B(3) SC]) (use MV B(1) H in \<open>auto simp: itemsX_def\<close>)
        have F1: "filter (\<lambda>z'. sem_equal z' z) zs1 = filter (\<lambda>z'. z' = z) zs1"
          using P1 H by (intro filter_cong) (auto simp: sem_equal_plain)
        have F2: "filter (\<lambda>z'. sem_equal z' z) zs2 = filter (\<lambda>z'. z' = z) zs2"
          using P2 P1 H by (intro filter_cong) (auto simp: sem_equal_plain)
        show "cx_eval \<omega> G ((''_bm'', y) # \<sigma>)
                  (XBin XEq (countA (itemsX L) (XVar ''_bm'')) (countA (itemsX R) (XVar ''_bm''))) =
                Some (CVBool (count_list xs1 z = count_list xs2 z))"
          using C1 C2 F1 F2 count_list_mset_eq[OF A(2)] count_list_mset_eq[OF B(2)]
          by (simp add: length_filter_eq_count)
      qed
    qed
    have "cx_eval \<omega> G \<sigma> (collEq T) =
          Some (CVBool (length xs1 = length xs2 \<and> (\<forall>z\<in>set zs1. count_list xs1 z = count_list xs2 z)))"
      using cy_all_rel[OF CNT] MV A(1) B(1) OTBag L12
      by (simp add: collEq_def itemsX_def valC_def cy_and_def)
    moreover have "(\<forall>z\<in>set zs1. count_list xs1 z = count_list xs2 z) =
                   (\<forall>z\<in>set xs1. count_list xs1 z = count_list xs2 z)" using S1 by simp
    ultimately show ?thesis
      using SEQ bag_eq_counts[of xs1 xs2]
      by (cases "length xs1 = length xs2") (auto dest: counts_length)
  qed (use CT in simp_all)
qed


lemma eqC_correct:
  assumes E: "binop_env \<sigma> cl cr" and RA: "Rv T a cl" and RB: "Rv T b cr"
      and CT: "is_collection_type T" and NR: "elem_type T \<noteq> OTReal"
  shows "cx_eval \<omega> G \<sigma> (eqC T neg) = Some (valS OTBool (CVBool (sem_equal a b \<noteq> neg)))"
proof -
  have EL: "cx_eval \<omega> G \<sigma> L = Some cl" "cx_eval \<omega> G \<sigma> R = Some cr"
    using E by (simp_all add: binop_env_def)
  have BL: "cx_eval \<omega> G \<sigma> (isB L) = Some (CVBool (a = SUndefined))" using eval_isB_Rv[OF EL(1) RA] .
  have BR: "cx_eval \<omega> G \<sigma> (isB R) = Some (CVBool (b = SUndefined))" using eval_isB_Rv[OF EL(2) RB] .
  show ?thesis
  proof (cases "a = SUndefined \<or> b = SUndefined")
    case True
    then show ?thesis using BL BR
      by (cases "a = SUndefined"; cases "b = SUndefined")
         (auto simp: eqC_def cy_and_def cy_xor_def valS_def sem_equal_def split: sem_value.splits)
  next
    case False
    then obtain xs1 xs2 where A: "a = SCollection xs1" "b = SCollection xs2"
      using Rv_coll[OF RA CT] Rv_coll[OF RB CT] by blast
    have CE: "cx_eval \<omega> G \<sigma> (collEq T) = Some (CVBool (sem_equal a b))"
      using collEq_correct[OF E RA[unfolded A(1)] RB[unfolded A(2)] CT NR] A by simp
    show ?thesis using BL BR CE False
      by (auto simp: eqC_def cy_and_def cy_xor_def valS_def)
  qed
qed

lemma numeric_result_some:
  "numeric_result ta tb = Some T \<Longrightarrow>
   is_numeric_type ta \<and> is_numeric_type tb \<and> T = num_join ta (coerced_type tb ta)"
  by (cases ta; cases tb) (simp_all add: num_join_def coerced_type_def)

lemma numeric_coerced:
  "is_numeric_type ta \<Longrightarrow> is_numeric_type tb \<Longrightarrow> is_numeric_type (coerced_type tb ta)"
  by (simp add: coerced_type_def)

lemma binop_member':
  assumes E: "binop_env \<sigma> cl cr" and RL: "Rv ta a cl" and RR: "Rv t b cr"
      and TA: "collection_element_type ta = Some t" and OP: "op \<in> {BCount, BIncludes, BExcludes}"
  shows "\<exists>c. cx_eval \<omega> G \<sigma> (tr_binop op ta tb) = Some c \<and>
             Rv (if op = BCount then OTInt else OTBool) (sem_binary op a b) c"
proof -
  have CT: "is_collection_type ta" "elem_type ta = t" using TA by (cases ta; simp)+
  show ?thesis
  proof (cases "a = SUndefined")
    case True
    have EL: "cx_eval \<omega> G \<sigma> L = Some cl" using E by (simp add: binop_env_def)
    have "cl = valC ta [] True" using RL True CT(1) by simp
    then show ?thesis using EL OP True by (auto simp: isB_def valC_def valS_def)
  next
    case False
    have "\<not> is_collection_type t" using Rv_coll_elem[OF RL CT(1) False] CT(2) by simp
    then show ?thesis using binop_member[OF E RL RR TA OP] by blast
  qed
qed

lemma eq_operand_types:
  assumes "ta = tb \<or> (is_numeric_type ta \<and> is_numeric_type tb)" "op \<in> {BEq, BNeq}"
  shows "coerced_type ta (operand_type op ta tb) = operand_type op ta tb \<and>
         coerced_type tb (operand_type op ta tb) = operand_type op ta tb"
  using assms by (cases ta; cases tb) (auto simp: operand_type_def coerced_type_def num_join_def)

lemma binop_eq:
  assumes E: "binop_env \<sigma> cl cr" and RL: "Rv t va cl" and RR: "Rv t vb cr"
      and NR: "is_collection_type t \<Longrightarrow> elem_type t \<noteq> OTReal" and OP: "op \<in> {BEq, BNeq}"
  shows "\<exists>c. cx_eval \<omega> G \<sigma> (tr_binop op t t') = Some c \<and> Rv OTBool (sem_binary op va vb) c"
proof (cases "is_collection_type t")
  case True
  then show ?thesis using eqC_correct[OF E RL RR True NR[OF True], of \<omega> G] OP by auto
next
  case False
  then show ?thesis using eqS_correct[OF E RL RR False, of \<omega> G] OP by auto
qed

lemma binop_correct:
  assumes TY: "infer_type M C \<Gamma> (OBinary op ea eb) = Some T"
      and TA: "infer_type M C \<Gamma> ea = Some ta" and TB: "infer_type M C \<Gamma> eb = Some tb"
      and PR: "cy_profile M C \<Gamma> (OBinary op ea eb)"
      and E: "binop_env \<sigma> cl cr"
      and RL: "Rv (coerced_type ta (operand_type op ta tb)) va cl"
      and RR: "Rv (coerced_type tb (operand_type op ta tb)) vb cr"
  shows "\<exists>c. cx_eval \<omega> G \<sigma> (tr_binop op (operand_type op ta tb)
                               (coerced_type tb (operand_type op ta tb))) = Some c \<and>
             Rv T (sem_binary op va vb) c"
proof -
  have T0: "infer_type M C \<Gamma> (OBinary op ea eb) =
            (case op of
               BAnd \<Rightarrow> if ta=OTBool \<and> tb=OTBool then Some OTBool else None
             | BOr \<Rightarrow> if ta=OTBool \<and> tb=OTBool then Some OTBool else None
             | BXor \<Rightarrow> if ta=OTBool \<and> tb=OTBool then Some OTBool else None
             | BImplies \<Rightarrow> if ta=OTBool \<and> tb=OTBool then Some OTBool else None
             | BEq \<Rightarrow> if ta=tb \<or> (is_numeric_type ta \<and> is_numeric_type tb) then Some OTBool else None
             | BNeq \<Rightarrow> if ta=tb \<or> (is_numeric_type ta \<and> is_numeric_type tb) then Some OTBool else None
             | BCount \<Rightarrow> (case collection_element_type ta of
                  Some t \<Rightarrow> if t=tb then Some OTInt else None | None \<Rightarrow> None)
             | BIncludes \<Rightarrow> (case collection_element_type ta of
                  Some t \<Rightarrow> if t=tb then Some OTBool else None | None \<Rightarrow> None)
             | BExcludes \<Rightarrow> (case collection_element_type ta of
                  Some t \<Rightarrow> if t=tb then Some OTBool else None | None \<Rightarrow> None)
             | BLt \<Rightarrow> if numeric_result ta tb \<noteq> None \<or> (ta=OTString \<and> tb=OTString) then Some OTBool else None
             | BLe \<Rightarrow> if numeric_result ta tb \<noteq> None \<or> (ta=OTString \<and> tb=OTString) then Some OTBool else None
             | BGt \<Rightarrow> if numeric_result ta tb \<noteq> None \<or> (ta=OTString \<and> tb=OTString) then Some OTBool else None
             | BGe \<Rightarrow> if numeric_result ta tb \<noteq> None \<or> (ta=OTString \<and> tb=OTString) then Some OTBool else None
             | BAdd \<Rightarrow> numeric_result ta tb
             | BSub \<Rightarrow> numeric_result ta tb
             | BMul \<Rightarrow> numeric_result ta tb
             | BIntDiv \<Rightarrow> if ta=OTInt \<and> tb=OTInt then Some OTInt else None
             | BIntMod \<Rightarrow> if ta=OTInt \<and> tb=OTInt then Some OTInt else None)"
    using TA TB by simp
  note TY' = TY[unfolded T0]
  have NOTEQ: "op \<notin> {BEq, BNeq} \<Longrightarrow> operand_type op ta tb = ta"
    by (simp add: operand_type_def)
  have CTa: "coerced_type ta ta = ta" by (simp add: coerced_type_def)
  consider (Bool) "op \<in> {BAnd, BOr, BXor, BImplies}" | (Div) "op \<in> {BIntDiv, BIntMod}"
    | (Eq) "op \<in> {BEq, BNeq}" | (Mem) "op \<in> {BCount, BIncludes, BExcludes}"
    | (Cmp) "op \<in> {BLt, BLe, BGt, BGe}" | (Arith) "op \<in> {BAdd, BSub, BMul}"
    by (cases op) auto
  then show ?thesis
  proof cases
    case Bool
    then show ?thesis
      by (elim insertE emptyE; use TY' RL RR binop_bool[OF E, of va vb op] NOTEQ in
            \<open>auto simp: coerced_type_def split: if_splits\<close>)
  next
    case Div
    then show ?thesis
      by (elim insertE emptyE; use TY' RL RR binop_intdiv[OF E, of va vb op] NOTEQ in
            \<open>auto simp: coerced_type_def split: if_splits\<close>)
  next
    case Eq
    have J: "ta = tb \<or> (is_numeric_type ta \<and> is_numeric_type tb)" "T = OTBool"
      using Eq by (elim insertE emptyE; use TY' in \<open>auto split: if_splits\<close>)+
    have N: "is_collection_type (operand_type op ta tb) \<Longrightarrow>
             elem_type (operand_type op ta tb) \<noteq> OTReal"
      using PR TA J(1) Eq by (cases ta; cases tb) (auto simp: operand_type_def num_join_def)
    have RL': "Rv (operand_type op ta tb) va cl" and RR': "Rv (operand_type op ta tb) vb cr"
      using RL RR eq_operand_types[OF J(1) Eq] by simp_all
    show ?thesis
      using binop_eq[OF E RL' RR' N Eq, where \<omega>=\<omega> and G=G
                     and t'="coerced_type tb (operand_type op ta tb)"] J(2) by simp
  next
    case Mem
    obtain t where ET: "collection_element_type ta = Some t" "t = tb"
        and T: "T = (if op = BCount then OTInt else OTBool)"
      using Mem by (elim insertE emptyE; use TY' in \<open>auto split: option.splits if_splits\<close>)
    have CT: "coerced_type ta ta = ta" "coerced_type tb ta = tb"
      using ET by (cases ta; simp add: coerced_type_def)+
    show ?thesis
      using binop_member'[OF E _ _ ET(1), of va vb op] RL RR CT ET T NOTEQ Mem by auto
  next
    case Cmp
    have J: "(ta = OTString \<and> coerced_type tb ta = OTString) \<or>
             (is_numeric_type ta \<and> is_numeric_type (coerced_type tb ta))" "T = OTBool"
      using Cmp by (elim insertE emptyE; use TY' numeric_result_some numeric_coerced in
                      \<open>auto simp: coerced_type_def split: if_splits\<close>)+
    show ?thesis
      using binop_cmp[OF E _ _ _ J(1), of va vb op] RL RR CTa NOTEQ J(2) Cmp by auto
  next
    case Arith
    have J: "is_numeric_type ta" "is_numeric_type tb" "T = num_join ta (coerced_type tb ta)"
      using Arith by (elim insertE emptyE; use TY' numeric_result_some in auto)+
    show ?thesis
      using binop_arith[OF E _ _ _ J(1) numeric_coerced[OF J(1,2)], of va vb op] RL RR CTa NOTEQ J(3) Arith
      by auto
  qed
qed


lemma unop_correct:
  assumes U: "map_of \<sigma> ''_u'' = Some c" and RV: "Rv S v c" and TY: "unop_typed op S T"
  shows "\<exists>c'. cx_eval \<omega> G \<sigma> (tr_unary op S (XVar ''_u'')) = Some c' \<and> Rv T (sem_unary op v) c'"
proof (cases op)
  case UNot then show ?thesis using TY unop_not[OF U, of v, where \<omega>=\<omega> and G=G] RV by simp
next
  case UNeg then show ?thesis using TY unop_neg[OF U RV, where \<omega>=\<omega> and G=G] by simp
next
  case UIsUndefined then show ?thesis using TY unop_isundef[OF U RV, where \<omega>=\<omega> and G=G] by simp
next
  case USize then show ?thesis using TY unop_size_like[OF U RV, of op, where \<omega>=\<omega> and G=G] by simp
next
  case UIsEmpty then show ?thesis using TY unop_size_like[OF U RV, of op, where \<omega>=\<omega> and G=G] by simp
next
  case UNotEmpty then show ?thesis using TY unop_size_like[OF U RV, of op, where \<omega>=\<omega> and G=G] by simp
next
  case USum then show ?thesis using TY unop_sum[OF U RV, where \<omega>=\<omega> and G=G] by simp
qed

lemma branch_join_coerced:
  "branch_join tt tf = Some T \<Longrightarrow> coerced_type tt T = T \<and> coerced_type tf T = T"
  by (cases tt; cases tf) (auto simp: coerced_type_def split: if_splits)

end
