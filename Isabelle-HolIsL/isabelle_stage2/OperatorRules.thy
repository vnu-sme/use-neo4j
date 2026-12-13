theory OperatorRules
  imports Simulation
begin

section \<open>Correctness of the operator rules\<close>

text \<open>
  Each lemma takes Cypher expressions whose values are related to the OCL
  operands and shows that every outcome of the Cypher expression produced
  by the rule, under Cypher's (nondeterministic) semantics, is a value
  related to the OCL result.
  Operands that the rule evaluates under extended records are given as
  families: \<open>EOK\<close> is any set of records closed under binding generated
  names, and an operand evaluates to a related value on every record of
  \<open>EOK\<close>.
\<close>

definition cinv :: "(oid \<Rightarrow> nat) \<Rightarrow> oid set \<Rightarrow> cval \<Rightarrow> sval" where
  "cinv \<gamma> Ob c = (THE x. svrel \<gamma> Ob x c)"

lemma cinv_eq:
  assumes "inj_on \<gamma> Ob" "svrel \<gamma> Ob x c"
  shows "cinv \<gamma> Ob c = x"
proof -
  have "svrel \<gamma> Ob x' c \<Longrightarrow> x' = x" for x'
    using assms by (cases x; cases x') (auto dest: inj_onD)
  then show ?thesis unfolding cinv_def using assms(2) by (rule the_equality[rotated])
qed

lemma cinv_zip:
  "inj_on \<gamma> Ob \<Longrightarrow> list_all2 (svrel \<gamma> Ob) xs ys \<Longrightarrow> (x, y) \<in> set (zip xs ys) \<Longrightarrow> cinv \<gamma> Ob y = x"
  by (rule cinv_eq) (auto dest: list_all2_in_zip)

lemma cnt_list: "cnt (mset xs) x = length (filter (oeq x) xs)"
  by (simp add: cnt_def flip: mset_filter size_mset)

definition gen_closed :: "(crecord \<Rightarrow> bool) \<Rightarrow> bool" where
  "gen_closed EOK \<longleftrightarrow> (\<forall>r g c. EOK r \<longrightarrow> is_gen g \<longrightarrow> EOK (r(g \<mapsto> c)))"

definition evals_to ::
  "pgraph \<Rightarrow> (crecord \<Rightarrow> bool) \<Rightarrow> (oid \<Rightarrow> nat) \<Rightarrow> oid set \<Rightarrow> cexpr \<Rightarrow> oval \<Rightarrow> bool" where
  "evals_to G EOK \<gamma> Ob e v \<longleftrightarrow> (\<forall>r. EOK r \<longrightarrow> allv (ceval G r e) (vrel \<gamma> Ob v))"

lemma evals_toD:
  "evals_to G EOK \<gamma> Ob e v \<Longrightarrow> EOK r \<Longrightarrow> allv (ceval G r e) (vrel \<gamma> Ob v)"
  unfolding evals_to_def by blast

lemma gen_closedD: "gen_closed EOK \<Longrightarrow> EOK r \<Longrightarrow> is_gen g \<Longrightarrow> EOK (r(g \<mapsto> c))"
  unfolding gen_closed_def by blast

subsection \<open>Typed values\<close>

lemma vty_bool:
  "val_ty M \<sigma> v TBool \<Longrightarrow> v = Undef \<or> (\<exists>b. v = VS (SBoolV b))"
  apply (cases v)
  subgoal for x by (cases x) auto
  by auto

lemma vty_num:
  "val_ty M \<sigma> v (TS s) \<Longrightarrow> is_num s \<Longrightarrow> \<exists>x. v = VS x \<and> (x = SUndef \<or> num_of x \<noteq> None)"
  by (cases v) (auto dest: sval_ty_num)

lemma vty_str:
  "val_ty M \<sigma> v TStr \<Longrightarrow> v = Undef \<or> (\<exists>t. v = VS (SStrV t))"
  apply (cases v)
  subgoal for x by (cases x) auto
  by auto

lemma vty_int:
  "val_ty M \<sigma> v TInt \<Longrightarrow> v = Undef \<or> (\<exists>i. v = VS (SIntV i))"
  apply (cases v)
  subgoal for x by (cases x) auto
  by auto

lemma vty_coll:
  "val_ty M \<sigma> v (TC k s) \<Longrightarrow> v = Undef \<or> (\<exists>A. v = VC k A \<and> (\<forall>x\<in>#A. sval_ty M \<sigma> x s))"
  by (cases v) auto

lemma vty_scalar: "val_ty M \<sigma> v (TS s) \<Longrightarrow> \<exists>x. v = VS x"
  by (cases v) auto

lemma vrel_coll:
  "vrel \<gamma> Ob (VC k A) c \<Longrightarrow> \<exists>xs ys. c = CList ys \<and> mset xs = A \<and> list_all2 (svrel \<gamma> Ob) xs ys"
  by (auto simp: mrel_def)

subsection \<open>Scalar operators\<close>

fun xarith :: "arith \<Rightarrow> cbinop" where
  "xarith AAdd = XAdd" | "xarith ASub = XSub" | "xarith AMul = XMul"

lemma arith_rel:
  assumes "svrel \<gamma> Ob a ca" "svrel \<gamma> Ob b cb"
      and "a = SUndef \<or> num_of a \<noteq> None" "b = SUndef \<or> num_of b \<noteq> None"
  shows "\<exists>c. c_arith (xarith op) ca cb = Some c \<and> vrel \<gamma> Ob (o_arith op (VS a) (VS b)) c"
  using assms
  by (cases a; cases b; cases op) (auto simp: c_arith_def)

fun xcmp :: "cmp \<Rightarrow> cbinop" where
  "xcmp CLt = XLt" | "xcmp CLe = XLe" | "xcmp CGt = XGt" | "xcmp CGe = XGe"

lemma cmp_rel:
  assumes "svrel \<gamma> Ob a ca" "svrel \<gamma> Ob b cb"
      and "((a = SUndef \<or> num_of a \<noteq> None) \<and> (b = SUndef \<or> num_of b \<noteq> None)) \<or>
           ((a = SUndef \<or> (\<exists>t. a = SStrV t)) \<and> (b = SUndef \<or> (\<exists>t. b = SStrV t)))"
  shows "\<exists>c. c_order (xcmp op) ca cb = Some c \<and> vrel \<gamma> Ob (o_cmp op (VS a) (VS b)) c"
  using assms
  by (cases a; cases b; cases op) (auto simp: c_order_def)

lemma bool_rel:
  assumes "svrel \<gamma> Ob a ca" "svrel \<gamma> Ob b cb"
      and "a \<in> {SUndef, SBoolV True, SBoolV False}" "b \<in> {SUndef, SBoolV True, SBoolV False}"
  shows "\<exists>c. bool_op k_and ca cb = Some c \<and> vrel \<gamma> Ob (o_and (VS a) (VS b)) c"
    and "\<exists>c. bool_op k_or ca cb = Some c \<and> vrel \<gamma> Ob (o_or (VS a) (VS b)) c"
    and "\<exists>c. bool_op k_xor ca cb = Some c \<and> vrel \<gamma> Ob (o_xor (VS a) (VS b)) c"
    and "\<exists>c. Option.bind (c_not ca) (\<lambda>na. bool_op k_or na cb) = Some c \<and>
            vrel \<gamma> Ob (o_implies (VS a) (VS b)) c"
  using assms by (auto simp: bool_op_def)


lemma vty_bool3:
  "val_ty M \<sigma> v TBool \<Longrightarrow> \<exists>a. v = VS a \<and> a \<in> {SUndef, SBoolV True, SBoolV False}"
  by (drule vty_bool) auto

subsection \<open>Unary operators\<close>

definition oadd :: "sval \<Rightarrow> sval \<Rightarrow> sval" where
  "oadd a x = to_sval (o_arith AAdd (VS a) (VS x))"

definition numu :: "sval \<Rightarrow> bool" where
  "numu x \<longleftrightarrow> x = SUndef \<or> num_of x \<noteq> None"

lemma oadd_numu: "numu a \<Longrightarrow> numu x \<Longrightarrow> numu (oadd a x)"
  by (cases a; cases x) (auto simp: oadd_def numu_def)

lemma foldl_oadd:
  assumes "numu a" "\<forall>x\<in>set xs. numu x"
  shows "foldl oadd a xs =
     (if SUndef \<in> set (a # xs) then SUndef
      else if \<forall>x\<in>set (a # xs). is_intv x then SIntV (sum_list (map int_of (a # xs)))
      else SRealV (sum_list (map real_of (a # xs))))"
  using assms
proof (induction xs arbitrary: a)
  case Nil
  then show ?case by (cases a) (auto simp: numu_def)
next
  case (Cons x xs)
  have N: "numu (oadd a x)" using Cons.prems oadd_numu by auto
  show ?case
    using Cons.prems Cons.IH[OF N]
    by (cases a; cases x) (auto simp: oadd_def numu_def)
qed

lemma o_sum_foldl:
  assumes "\<forall>x\<in>set xs. numu x"
  shows "o_sum (mset xs) = foldl oadd (SIntV 0) xs"
proof -
  have NU: "(\<forall>x\<in>set xs. num_of x \<noteq> None) \<longleftrightarrow> SUndef \<notin> set xs"
    using assms by (force simp: numu_def)
  show ?thesis
    unfolding foldl_oadd[OF _ assms, of "SIntV 0", simplified numu_def, simplified]
    using NU by (auto simp: o_sum_def sum_mset_sum_list[symmetric])
qed

lemma reduce_rel:
  assumes "list_all2 (svrel \<gamma> Ob) xs ys" "\<forall>x\<in>set xs. numu x"
  shows "svrel \<gamma> Ob a ca \<Longrightarrow> numu a \<Longrightarrow>
         \<exists>c. c_reduce (\<lambda>acc v. c_arith XAdd acc v) ca ys = Some c \<and> svrel \<gamma> Ob (foldl oadd a xs) c"
  using assms
proof (induction arbitrary: a ca rule: list_all2_induct)
  case (Cons x xs y ys)
  obtain c1 where C1: "c_arith XAdd ca y = Some c1" "vrel \<gamma> Ob (o_arith AAdd (VS a) (VS x)) c1"
    using arith_rel[of \<gamma> Ob a ca x y AAdd] Cons.prems Cons.hyps(1) by (auto simp: numu_def)
  have "svrel \<gamma> Ob (oadd a x) c1"
    using C1(2) by (cases a; cases x) (auto simp: oadd_def)
  moreover have "numu (oadd a x)" using Cons.prems oadd_numu by auto
  ultimately show ?case using Cons.IH[of "oadd a x" c1] Cons.prems C1(1) by auto
qed simp

lemma size_rel:
  assumes EV: "allv (ceval G r E) (vrel \<gamma> Ob v)" and V: "v = Undef \<or> (\<exists>A. v = VC k A)"
  shows "allv (ceval G r (size_of E)) (vrel \<gamma> Ob (un_sem USize v))"
  unfolding ceval_size_of
  by (rule allv_image[OF EV]) (use V in \<open>auto simp: mrel_length\<close>)

lemma un_rule:
  assumes EV: "allv (ceval G r E) (vrel \<gamma> Ob v)"
      and TY: "val_ty M \<sigma> v T" and UT: "unop_type op T = Some U"
  shows "allv (ceval G r (tr_un op E)) (vrel \<gamma> Ob (un_sem op v))"
proof (cases op)
  case UNot
  with UT have "T = TBool" by (cases "(op, T)" rule: unop_type.cases) auto
  then obtain a where A: "v = VS a" "a \<in> {SUndef, SBoolV True, SBoolV False}" using vty_bool3 TY by blast
  show ?thesis unfolding UNot tr_un.simps ceval_in.simps
    by (rule allv_image[OF EV]) (use A in auto)
next
  case UNeg
  with UT obtain s where "T = TS s" "is_num s"
    by (cases "(op, T)" rule: unop_type.cases) (auto split: if_splits)
  then obtain a where A: "v = VS a" "a = SUndef \<or> num_of a \<noteq> None" using vty_num TY by blast
  show ?thesis unfolding UNeg tr_un.simps ceval_in.simps dchk_exact
    by (rule allv_image[OF EV]) (use A in \<open>cases a; auto\<close>)
next
  case UIsUndef
  show ?thesis unfolding UIsUndef tr_un.simps ceval_in.simps
    by (rule allv_image[OF EV]) (cases v; auto dest: svrel_null_iff)
next
  case USize
  with UT obtain k s where "T = TC k s" by (cases "(op, T)" rule: unop_type.cases) auto
  then have "v = Undef \<or> (\<exists>A. v = VC k A)" using vty_coll TY by blast
  then show ?thesis using size_rel[OF EV] USize by simp
next
  case UIsEmpty
  with UT obtain k s where "T = TC k s" by (cases "(op, T)" rule: unop_type.cases) auto
  then have V: "v = Undef \<or> (\<exists>A. v = VC k A)" using vty_coll TY by blast
  have S: "allv (ceval G r (size_of E)) (vrel \<gamma> Ob (un_sem USize v))" by (rule size_rel[OF EV V])
  show ?thesis
    unfolding UIsEmpty tr_un.simps int_lit_def
    by (simp only: ceval_in.simps dchk_exact lit_val.simps image_Times_single_right bin_in_exact)
       (rule allv_image[OF S], use V in auto)
next
  case UNotEmpty
  with UT obtain k s where "T = TC k s" by (cases "(op, T)" rule: unop_type.cases) auto
  then have V: "v = Undef \<or> (\<exists>A. v = VC k A)" using vty_coll TY by blast
  have S: "allv (ceval G r (size_of E)) (vrel \<gamma> Ob (un_sem USize v))" by (rule size_rel[OF EV V])
  show ?thesis
    unfolding UNotEmpty tr_un.simps int_lit_def
    by (simp only: ceval_in.simps dchk_exact lit_val.simps image_Times_single_right bin_in_exact)
       (rule allv_image[OF S], use V in \<open>auto simp: c_order_def zero_less_iff_neq_zero\<close>)
next
  case USum
  with UT obtain k s where T: "T = TC k s" "is_num s"
    by (cases "(op, T)" rule: unop_type.cases) (auto split: if_splits)
  have STEP: "ceval G (r(gAcc \<mapsto> acc, gX \<mapsto> y)) (EBin XAdd (EVar gAcc) (EVar gX)) = {c_arith XAdd acc y}"
    for acc y by simp
  have RED: "c_reduce_s (\<lambda>acc y. ceval G (r(gAcc \<mapsto> acc, gX \<mapsto> y)) (EBin XAdd (EVar gAcc) (EVar gX))) a vs =
             {c_reduce (\<lambda>acc y. c_arith XAdd acc y) a vs}" for a vs
    by (rule c_reduce_s_single) (rule STEP)
  have E: "ceval G r (tr_un USum E) =
           bindS (ceval G r E) (\<lambda>lv. case lv of CNull \<Rightarrow> {Some CNull}
              | CList vs \<Rightarrow> {c_reduce (\<lambda>acc y. c_arith XAdd acc y) (CInt 0) vs} | _ \<Rightarrow> {None})"
    by (simp only: tr_un.simps int_lit_def ceval_in.simps(1) ceval_in.simps(15) dchk_exact lit_val.simps RED
                   bindS_insert bindS_empty Un_empty_right option.case)
  show ?thesis
    unfolding USum E
  proof (rule allv_bindS[OF EV])
    fix c assume R: "vrel \<gamma> Ob v c"
    show "allv (case c of CNull \<Rightarrow> {Some CNull}
              | CList vs \<Rightarrow> {c_reduce (\<lambda>acc y. c_arith XAdd acc y) (CInt 0) vs} | _ \<Rightarrow> {None})
            (vrel \<gamma> Ob (un_sem USum v))"
    proof (cases v)
      case (VS x)
      with TY T have "x = SUndef" by simp
      then show ?thesis using VS R by simp
    next
      case (VC k' A)
      with TY T have EL: "\<forall>x\<in>#A. sval_ty M \<sigma> x s" by simp
      obtain xs ys where C: "c = CList ys" "mset xs = A" "list_all2 (svrel \<gamma> Ob) xs ys"
        using R VC by (auto simp: mrel_def)
      have NU: "\<forall>x\<in>set xs. numu x"
        using EL C(2) T(2) sval_ty_num by (fastforce simp: numu_def)
      obtain c' where "c_reduce (\<lambda>acc v. c_arith XAdd acc v) (CInt 0) ys = Some c'"
          "svrel \<gamma> Ob (foldl oadd (SIntV 0) xs) c'"
        using reduce_rel[OF C(3) NU, of "SIntV 0" "CInt 0"] by (auto simp: numu_def)
      then show ?thesis using C VC o_sum_foldl[OF NU] by simp
    qed
  qed
qed

subsection \<open>Collections: element-wise reasoning through the inverse of \<open>svrel\<close>\<close>

context
  fixes \<gamma> :: "oid \<Rightarrow> nat" and Ob :: "oid set"
  assumes INJ: "inj_on \<gamma> Ob"
begin

lemma cinv_right: "list_all2 (svrel \<gamma> Ob) xs ys \<Longrightarrow> y \<in> set ys \<Longrightarrow> svrel \<gamma> Ob (cinv \<gamma> Ob y) y"
  using list_all2_right_rel cinv_eq[OF INJ] by metis

lemma ex_cinv:
  assumes L: "list_all2 (svrel \<gamma> Ob) xs ys"
  shows "(\<exists>y\<in>set ys. P (cinv \<gamma> Ob y)) = (\<exists>x\<in>set xs. P x)"
proof -
  have "(\<exists>x\<in>set xs. P x) = (\<exists>y\<in>set ys. P (cinv \<gamma> Ob y))"
    by (rule list_all2_bex_iff[OF L]) (simp add: cinv_zip[OF INJ L])
  then show ?thesis by simp
qed

lemma all_cinv:
  assumes L: "list_all2 (svrel \<gamma> Ob) xs ys"
  shows "(\<forall>y\<in>set ys. P (cinv \<gamma> Ob y)) = (\<forall>x\<in>set xs. P x)"
proof -
  have "(\<forall>x\<in>set xs. P x) = (\<forall>y\<in>set ys. P (cinv \<gamma> Ob y))"
    by (rule list_all2_ball_iff[OF L]) (simp add: cinv_zip[OF INJ L])
  then show ?thesis by simp
qed

lemma filter_cinv:
  assumes L: "list_all2 (svrel \<gamma> Ob) xs ys"
  shows "list_all2 (svrel \<gamma> Ob) (filter P xs) (filter (\<lambda>y. P (cinv \<gamma> Ob y)) ys)"
  by (rule list_all2_filter[OF L]) (simp add: cinv_zip[OF INJ L])

lemma length_filter_cinv:
  assumes L: "list_all2 (svrel \<gamma> Ob) xs ys"
  shows "length (filter (\<lambda>y. P (cinv \<gamma> Ob y)) ys) = length (filter P xs)"
  using list_all2_lengthD[OF filter_cinv[OF L]] by simp

text \<open>\<open>size([_y IN l WHERE x ~ _y])\<close> counts the elements equal to \<open>x\<close>.\<close>

lemma count_in_eval:
  assumes RL: "r l = Some (CList ys)" and L: "list_all2 (svrel \<gamma> Ob) xs ys"
      and RX: "r x = Some cx" and XV: "svrel \<gamma> Ob v cx" and NE: "l \<noteq> gY" "x \<noteq> gY"
  shows "ceval G r (count_in l x) = {Some (CInt (int (cnt (mset xs) v)))}"
proof -
  have W: "ceval G (r(gY \<mapsto> y)) (eqv x gY) = {Some (CBool (oeq v (cinv \<gamma> Ob y)))}"
    if "y \<in> set ys" for y
    by (rule ceval_eqv[OF INJ]) (use RX NE XV cinv_right[OF L that] in simp_all)
  have LC: "ceval G r (EListComp gY (EVar l) (Some (eqv x gY)) None) =
            {map_option CList (c_comp (\<lambda>y. Some (CBool (oeq v (cinv \<gamma> Ob y)))) Some ys)}"
    by (rule ceval_listcomp_det) (simp_all add: RL W)
  have C: "c_comp (\<lambda>y. Some (CBool (oeq v (cinv \<gamma> Ob y)))) Some ys = Some (filter (\<lambda>y. oeq v (cinv \<gamma> Ob y)) ys)"
    by (rule c_comp_filter) simp
  show ?thesis
    using LC C length_filter_cinv[OF L, of "oeq v"]
    by (simp add: count_in_def ceval_size_of cnt_list del: ceval_in.simps(13))
qed

text \<open>\<open>any(_x IN l WHERE _x ~ b)\<close> for the value bound to \<open>b\<close>.\<close>

lemma member_any_eval:
  assumes RL: "r l = Some (CList ys)" and L: "list_all2 (svrel \<gamma> Ob) xs ys"
      and RB: "r b = Some cb" and BV: "svrel \<gamma> Ob v cb" and NE: "b \<noteq> gX"
  shows "ceval G r (EQuant QAny gX (EVar l) (eqv gX b)) = {Some (CBool (0 < cnt (mset xs) v))}"
    and "ceval G r (EQuant QNone gX (EVar l) (eqv gX b)) = {Some (CBool (cnt (mset xs) v = 0))}"
proof -
  have W: "ceval G (r(gX \<mapsto> y)) (eqv gX b) = {Some (CBool (oeq v (cinv \<gamma> Ob y)))}"
    if "y \<in> set ys" for y
    using ceval_eqv[OF INJ, of "r(gX \<mapsto> y)" gX y b cb "cinv \<gamma> Ob y" v G]
          cinv_right[OF L that] RB NE BV
    by (simp add: oeq_sym)
  have L0: "ceval G r (EVar l) = {Some (CList ys)}" using RL by simp
  have E: "(\<exists>y\<in>set ys. oeq v (cinv \<gamma> Ob y)) = (0 < cnt (mset xs) v)"
    using ex_cinv[OF L, of "oeq v"] by (simp add: cnt_list length_filter_pos filter_empty_conv)
  show "ceval G r (EQuant QAny gX (EVar l) (eqv gX b)) = {Some (CBool (0 < cnt (mset xs) v))}"
    using quant_eval(2)[OF L0 W] E by simp
  show "ceval G r (EQuant QNone gX (EVar l) (eqv gX b)) = {Some (CBool (cnt (mset xs) v = 0))}"
    using quant_eval(3)[OF L0 W] E by simp
qed

text \<open>Set equality and Bag equality of the lists bound to \<open>_a\<close> and \<open>_b\<close>.\<close>

lemma set_eq_c_eval:
  assumes RA: "r gA = Some (CList ys1)" and RB: "r gB = Some (CList ys2)"
      and L1: "list_all2 (svrel \<gamma> Ob) xs1 ys1" and L2: "list_all2 (svrel \<gamma> Ob) xs2 ys2"
  shows "ceval G r set_eq_c = {Some (CBool (set_eq (mset xs1) (mset xs2)))}"
proof -
  have L12: "list_all2 (svrel \<gamma> Ob) (xs1 @ xs2) (ys1 @ ys2)"
    using L1 L2 by (rule list_all2_appendI)
  have AB: "ceval G r (EBin XAdd (EVar gA) (EVar gB)) = {Some (CList (ys1 @ ys2))}"
    using RA RB by (simp add: c_arith_def)
  have ANY: "ceval G (r(gX \<mapsto> z)) (EQuant QAny gY (EVar l) (eqv gX gY)) =
               {Some (CBool (\<exists>x\<in>set xs. oeq (cinv \<gamma> Ob z) x))}"
    if "svrel \<gamma> Ob (cinv \<gamma> Ob z) z" "r l = Some (CList ys)" "list_all2 (svrel \<gamma> Ob) xs ys"
       "l \<noteq> gX" for z l ys xs
  proof -
    have W: "ceval G (r(gX \<mapsto> z, gY \<mapsto> y)) (eqv gX gY) =
               {Some (CBool (oeq (cinv \<gamma> Ob z) (cinv \<gamma> Ob y)))}" if "y \<in> set ys" for y
      by (rule ceval_eqv[OF INJ]) (use \<open>svrel \<gamma> Ob (cinv \<gamma> Ob z) z\<close> cinv_right[OF \<open>list_all2 _ xs ys\<close> that]
          in simp_all)
    have L0: "ceval G (r(gX \<mapsto> z)) (EVar l) = {Some (CList ys)}" using that by simp
    show ?thesis
      using quant_eval(2)[OF L0 W] ex_cinv[OF that(3), of "oeq (cinv \<gamma> Ob z)"]
      by simp
  qed
  have BODY: "ceval G (r(gX \<mapsto> z))
                (EBin XEq (EQuant QAny gY (EVar gA) (eqv gX gY)) (EQuant QAny gY (EVar gB) (eqv gX gY))) =
              {Some (CBool ((\<exists>x\<in>set xs1. oeq (cinv \<gamma> Ob z) x) = (\<exists>x\<in>set xs2. oeq (cinv \<gamma> Ob z) x)))}"
    if "z \<in> set (ys1 @ ys2)" for z
    using ANY[OF cinv_right[OF L12 that] RA L1] ANY[OF cinv_right[OF L12 that] RB L2]
    by (simp del: ceval_in.simps(14))
  have "ceval G r set_eq_c =
          {Some (CBool (\<forall>z\<in>set (ys1 @ ys2).
             (\<exists>x\<in>set xs1. oeq (cinv \<gamma> Ob z) x) = (\<exists>x\<in>set xs2. oeq (cinv \<gamma> Ob z) x)))}"
    unfolding set_eq_c_def by (rule quant_eval(1)[OF AB BODY])
  also have "\<dots> = {Some (CBool (set_eq (mset xs1) (mset xs2)))}"
    using all_cinv[OF L12, of "\<lambda>w. (\<exists>x\<in>set xs1. oeq w x) = (\<exists>x\<in>set xs2. oeq w x)"]
    by (simp add: set_eq_def)
  finally show ?thesis .
qed

lemma bag_eq_c_eval:
  assumes RA: "r gA = Some (CList ys1)" and RB: "r gB = Some (CList ys2)"
      and L1: "list_all2 (svrel \<gamma> Ob) xs1 ys1" and L2: "list_all2 (svrel \<gamma> Ob) xs2 ys2"
  shows "ceval G r bag_eq_c = {Some (CBool (bag_eq (mset xs1) (mset xs2)))}"
proof -
  have L12: "list_all2 (svrel \<gamma> Ob) (xs1 @ xs2) (ys1 @ ys2)"
    using L1 L2 by (rule list_all2_appendI)
  have AB: "ceval G r (EBin XAdd (EVar gA) (EVar gB)) = {Some (CList (ys1 @ ys2))}"
    using RA RB by (simp add: c_arith_def)
  have BODY: "ceval G (r(gX \<mapsto> z)) (EBin XEq (count_in gA gX) (count_in gB gX)) =
              {Some (CBool (cnt (mset xs1) (cinv \<gamma> Ob z) = cnt (mset xs2) (cinv \<gamma> Ob z)))}"
    if "z \<in> set (ys1 @ ys2)" for z
  proof -
    have Z: "svrel \<gamma> Ob (cinv \<gamma> Ob z) z" by (rule cinv_right[OF L12 that])
    show ?thesis
      using count_in_eval[of "r(gX \<mapsto> z)" gA ys1 xs1 gX z "cinv \<gamma> Ob z" G]
            count_in_eval[of "r(gX \<mapsto> z)" gB ys2 xs2 gX z "cinv \<gamma> Ob z" G] RA RB L1 L2 Z
      by simp
  qed
  have "ceval G r bag_eq_c =
          {Some (CBool (\<forall>z\<in>set (ys1 @ ys2). cnt (mset xs1) (cinv \<gamma> Ob z) = cnt (mset xs2) (cinv \<gamma> Ob z)))}"
    unfolding bag_eq_c_def by (rule quant_eval(1)[OF AB BODY])
  also have "\<dots> = {Some (CBool (bag_eq (mset xs1) (mset xs2)))}"
    using all_cinv[OF L12, of "\<lambda>w. cnt (mset xs1) w = cnt (mset xs2) w"]
    by (simp add: bag_eq_def)
  finally show ?thesis .
qed

end


subsection \<open>Binary operators\<close>

lemma eval_bind2:
  assumes GC: "gen_closed EOK" and EA: "evals_to G EOK \<gamma> Ob A va"
      and EB: "evals_to G EOK \<gamma> Ob B vb" and R: "EOK r"
      and BODY: "\<And>ca cb. vrel \<gamma> Ob va ca \<Longrightarrow> vrel \<gamma> Ob vb cb \<Longrightarrow> EOK (r(gA \<mapsto> ca, gB \<mapsto> cb)) \<Longrightarrow>
                          allv (ceval G (r(gA \<mapsto> ca, gB \<mapsto> cb)) body) Q"
  shows "allv (ceval G r (bind gA A (bind gB B body))) Q"
  unfolding ceval_bind
proof (rule allv_bindS[OF evals_toD[OF EA R]])
  fix ca assume CA: "vrel \<gamma> Ob va ca"
  have R1: "EOK (r(gA \<mapsto> ca))" by (rule gen_closedD[OF GC R]) simp
  show "allv (bindS (ceval G (r(gA \<mapsto> ca)) B) (\<lambda>c. ceval G (r(gA \<mapsto> ca, gB \<mapsto> c)) body)) Q"
  proof (rule allv_bindS[OF evals_toD[OF EB R1]])
    fix cb assume CB: "vrel \<gamma> Ob vb cb"
    have R2: "EOK (r(gA \<mapsto> ca, gB \<mapsto> cb))" by (rule gen_closedD[OF GC R1]) simp
    show "allv (ceval G (r(gA \<mapsto> ca, gB \<mapsto> cb)) body) Q" by (rule BODY[OF CA CB R2])
  qed
qed

lemma vty_set:
  "val_ty M \<sigma> v (TC k s) \<Longrightarrow> v = Undef \<or> (\<exists>A. v = VC k A)"
  by (cases v) auto

lemma eq_rule:
  assumes INJ: "inj_on \<gamma> Ob" and GC: "gen_closed EOK"
      and EA: "evals_to G EOK \<gamma> Ob A va" and EB: "evals_to G EOK \<gamma> Ob B vb"
      and TA: "val_ty M \<sigma> va Ta" and TB: "val_ty M \<sigma> vb Tb" and ET: "eq_type k Ta Tb = Some U"
  shows "evals_to G EOK \<gamma> Ob (tr_eq k A B) (VS (SBoolV (val_eq k va vb)))"
  unfolding evals_to_def
proof (intro allI impI)
  fix r assume R: "EOK r"
  show "allv (ceval G r (tr_eq k A B)) (vrel \<gamma> Ob (VS (SBoolV (val_eq k va vb))))"
    unfolding tr_eq_def
  proof (rule eval_bind2[OF GC EA EB R])
    fix ca cb assume CA: "vrel \<gamma> Ob va ca" and CB: "vrel \<gamma> Ob vb cb"
    let ?r2 = "r(gA \<mapsto> ca, gB \<mapsto> cb)"
    have G2: "?r2 gA = Some ca" "?r2 gB = Some cb" by simp_all
    show "allv (ceval G ?r2 (ECase [(EIsNull (EVar gA), EIsNull (EVar gB)), (EIsNull (EVar gB), EFalse)]
                              (Some (eq_body k))))
               (vrel \<gamma> Ob (VS (SBoolV (val_eq k va vb))))"
    proof (cases k)
      case EqVal
      with ET obtain s t where "Ta = TS s" "Tb = TS t" by (cases "(k, Ta, Tb)" rule: eq_type.cases) auto
      then obtain a b where AB: "va = VS a" "vb = VS b" using TA TB vty_scalar by blast
      have "ceval G ?r2 (eqv gA gB) = {Some (CBool (oeq a b))}"
        by (rule ceval_eqv[OF INJ, where r = "r(gA \<mapsto> ca, gB \<mapsto> cb)" and a = gA and b = gB
                                           and ca = ca and cb = cb, OF G2]) (use CA CB AB in simp_all)
      then show ?thesis using EqVal AB by (simp only: eqv_def eq_body.simps) simp
    next
      case EqSet
      with ET have T: "Ta = TC KSet (case Ta of TC _ s \<Rightarrow> s)" "Tb = TC KSet (case Tb of TC _ s \<Rightarrow> s)"
        by (cases "(k, Ta, Tb)" rule: eq_type.cases; simp)+
      have "va = Undef \<or> (\<exists>X. va = VC KSet X)" "vb = Undef \<or> (\<exists>X. vb = VC KSet X)"
        using vty_set[of M \<sigma> va KSet] vty_set[of M \<sigma> vb KSet] TA TB T by metis+
      then show ?thesis
      proof (elim disjE exE)
        fix X Y assume V: "va = VC KSet X" "vb = VC KSet Y"
        obtain xs1 ys1 xs2 ys2 where "ca = CList ys1" "mset xs1 = X" "list_all2 (svrel \<gamma> Ob) xs1 ys1"
            "cb = CList ys2" "mset xs2 = Y" "list_all2 (svrel \<gamma> Ob) xs2 ys2"
          using CA CB V by (auto simp: mrel_def)
        then show ?thesis using set_eq_c_eval[OF INJ, of ?r2 ys1 ys2 xs1 xs2 G] V EqSet by simp
      qed (use CA CB EqSet in \<open>auto simp: mrel_def\<close>)
    next
      case EqBag
      with ET have T: "Ta = TC KBag (case Ta of TC _ s \<Rightarrow> s)" "Tb = TC KBag (case Tb of TC _ s \<Rightarrow> s)"
        by (cases "(k, Ta, Tb)" rule: eq_type.cases; simp)+
      have "va = Undef \<or> (\<exists>X. va = VC KBag X)" "vb = Undef \<or> (\<exists>X. vb = VC KBag X)"
        using vty_set[of M \<sigma> va KBag] vty_set[of M \<sigma> vb KBag] TA TB T by metis+
      then show ?thesis
      proof (elim disjE exE)
        fix X Y assume V: "va = VC KBag X" "vb = VC KBag Y"
        obtain xs1 ys1 xs2 ys2 where "ca = CList ys1" "mset xs1 = X" "list_all2 (svrel \<gamma> Ob) xs1 ys1"
            "cb = CList ys2" "mset xs2 = Y" "list_all2 (svrel \<gamma> Ob) xs2 ys2"
          using CA CB V by (auto simp: mrel_def)
        then show ?thesis using bag_eq_c_eval[OF INJ, of ?r2 ys1 ys2 xs1 xs2 G] V EqBag by simp
      qed (use CA CB EqBag in \<open>auto simp: mrel_def\<close>)
    qed
  qed
qed

lemma member_rule:
  assumes INJ: "inj_on \<gamma> Ob" and GC: "gen_closed EOK"
      and EA: "evals_to G EOK \<gamma> Ob A va" and EB: "evals_to G EOK \<gamma> Ob B vb"
      and TA: "val_ty M \<sigma> va (TC k s)" and TB: "val_ty M \<sigma> vb (TS t)"
      and OP: "op \<in> {BIncludes, BExcludes, BCount}"
  shows "evals_to G EOK \<gamma> Ob (tr_bin op A B) (bin_sem op va vb)"
  unfolding evals_to_def
proof (intro allI impI)
  fix r assume R: "EOK r"
  obtain v where VB: "vb = VS v" using TB vty_scalar by blast
  have TR: "tr_bin op A B = tr_member (if op = BCount then int_lit 0 else EFalse)
              (if op = BIncludes then EQuant QAny gX (EVar gA) (eqv gX gB)
               else if op = BExcludes then EQuant QNone gX (EVar gA) (eqv gX gB) else count_in gA gB) A B"
    using OP by auto
  show "allv (ceval G r (tr_bin op A B)) (vrel \<gamma> Ob (bin_sem op va vb))"
    unfolding TR tr_member_def
  proof (rule eval_bind2[OF GC EA EB R])
    fix ca cb assume CA: "vrel \<gamma> Ob va ca" and CB: "vrel \<gamma> Ob vb cb"
    let ?r2 = "r(gA \<mapsto> ca, gB \<mapsto> cb)"
    have SB: "svrel \<gamma> Ob v cb" using CB VB by simp
    have "va = Undef \<or> (\<exists>X. va = VC k X)" using vty_set TA by blast
    then show "allv (ceval G ?r2 (ECase [(EIsNull (EVar gA), if op = BCount then int_lit 0 else EFalse)]
                  (Some (if op = BIncludes then EQuant QAny gX (EVar gA) (eqv gX gB)
                         else if op = BExcludes then EQuant QNone gX (EVar gA) (eqv gX gB)
                         else count_in gA gB))))
               (vrel \<gamma> Ob (bin_sem op va vb))"
    proof (elim disjE exE)
      assume "va = Undef"
      then have "ca = CNull" using CA by simp
      then show ?thesis using OP VB \<open>va = Undef\<close> by (auto simp: int_lit_def)
    next
      fix X assume VA: "va = VC k X"
      obtain xs ys where C: "ca = CList ys" "mset xs = X" "list_all2 (svrel \<gamma> Ob) xs ys"
        using CA VA by (auto simp: mrel_def)
      have R2: "?r2 gA = Some (CList ys)" "?r2 gB = Some cb" using C by simp_all
      note M = member_any_eval[OF INJ, where r = "r(gA \<mapsto> ca, gB \<mapsto> cb)" and l = gA and b = gB,
                               OF R2(1) C(3) R2(2) SB]
      note N = count_in_eval[OF INJ, where r = "r(gA \<mapsto> ca, gB \<mapsto> cb)" and l = gA and x = gB,
                             OF R2(1) C(3) R2(2) SB]
      show ?thesis
        using OP VA VB C M N by (auto simp del: ceval_in.simps(14))
    qed
  qed
qed

lemma divmod_rule:
  assumes GC: "gen_closed EOK"
      and EA: "evals_to G EOK \<gamma> Ob A va" and EB: "evals_to G EOK \<gamma> Ob B vb"
      and TA: "val_ty M \<sigma> va TInt" and TB: "val_ty M \<sigma> vb TInt"
  shows "evals_to G EOK \<gamma> Ob (tr_divmod XDiv A B) (o_div va vb)"
    and "evals_to G EOK \<gamma> Ob (tr_divmod XMod A B) (o_mod va vb)"
proof -
  have VA: "va = Undef \<or> (\<exists>i. va = VS (SIntV i))" and VB: "vb = Undef \<or> (\<exists>i. vb = VS (SIntV i))"
    using vty_int TA TB by blast+
  have *: "allv (ceval G r (tr_divmod op A B)) (vrel \<gamma> Ob (if op = XDiv then o_div va vb else o_mod va vb))"
    if R: "EOK r" and OP: "op = XDiv \<or> op = XMod" for r op
    unfolding tr_divmod_def ceval_bind
  proof (rule allv_bindS[OF evals_toD[OF EB R]])
    fix cb assume CB: "vrel \<gamma> Ob vb cb"
    have R1: "EOK (r(gB \<mapsto> cb))" by (rule gen_closedD[OF GC R]) simp
    have EA1: "\<forall>u\<in>ceval G (r(gB \<mapsto> cb)) A. \<exists>c. u = Some c \<and> vrel \<gamma> Ob va c"
      using evals_toD[OF EA R1] unfolding allv_def .
    show "allv (ceval G (r(gB \<mapsto> cb))
                 (ECase [(EBin XEq (EVar gB) (int_lit 0), ENullE)] (Some (EBin op A (EVar gB)))))
               (vrel \<gamma> Ob (if op = XDiv then o_div va vb else o_mod va vb))"
    proof (rule allv_case)
      fix cs vs dv
      assume "list_all2 (\<lambda>u b. u \<in> ceval G (r(gB \<mapsto> cb)) (fst b)) cs [(EBin XEq (EVar gB) (int_lit 0), ENullE)]"
        "list_all2 (\<lambda>u b. u \<in> ceval G (r(gB \<mapsto> cb)) (snd b)) vs [(EBin XEq (EVar gB) (int_lit 0), ENullE)]"
        "dv \<in> (case Some (EBin op A (EVar gB)) of None \<Rightarrow> {Some CNull} | Some e \<Rightarrow> ceval G (r(gB \<mapsto> cb)) e)"
      then have CS: "cs = [Some (c_eq cb (CInt 0))]" "vs = [Some CNull]"
          and DV: "\<exists>u\<in>ceval G (r(gB \<mapsto> cb)) A. dv = bin_in exact_dom op u (Some cb)"
        by (auto simp: list_all2_Cons2 int_lit_def)
      show "\<exists>y. c_case (zip cs vs) dv = Some y \<and> vrel \<gamma> Ob (if op = XDiv then o_div va vb else o_mod va vb) y"
      proof -
        from DV obtain u where U: "u \<in> ceval G (r(gB \<mapsto> cb)) A" "dv = bin_in exact_dom op u (Some cb)"
          by blast
        from EA1 U(1) obtain c where C: "u = Some c" "vrel \<gamma> Ob va c" by blast
        have DV': "dv = c_binop op c cb" using U(2) C(1) by simp
        have CC: "c = CNull \<or> (\<exists>i. va = VS (SIntV i) \<and> c = CInt i)"
          using VA C(2) by auto
        from VB show ?thesis
        proof (elim disjE exE)
          assume "vb = Undef"
          then have "cb = CNull" using CB by simp
          then show ?thesis using CS DV' OP \<open>vb = Undef\<close> by (auto simp: c_div_def c_mod_def)
        next
          fix j assume VBj: "vb = VS (SIntV j)"
          then have CBj: "cb = CInt j" using CB by simp
          show ?thesis
          proof (cases "j = 0")
            case True
            then show ?thesis using CS CBj VBj VA by auto
          next
            case False
            from CC show ?thesis
            proof (elim disjE exE conjE)
              assume "c = CNull"
              then have "va = Undef" using VA C(2) by auto
              then show ?thesis using CS DV' OP CBj VBj False \<open>c = CNull\<close> by (auto simp: c_div_def c_mod_def)
            next
              fix i assume "va = VS (SIntV i)" "c = CInt i"
              then show ?thesis using CS DV' OP CBj VBj False by (auto simp: c_div_def c_mod_def)
            qed
          qed
        qed
      qed
    qed
  qed
  show "evals_to G EOK \<gamma> Ob (tr_divmod XDiv A B) (o_div va vb)"
    unfolding evals_to_def using *[of _ XDiv] by simp
  show "evals_to G EOK \<gamma> Ob (tr_divmod XMod A B) (o_mod va vb)"
    unfolding evals_to_def using *[of _ XMod] by simp
qed

lemma sval_ty_str: "sval_ty M \<sigma> a (SPrim TString) \<Longrightarrow> a = SUndef \<or> (\<exists>t. a = SStrV t)"
  by (cases a) auto

lemma evals_binop:
  assumes EA: "evals_to G EOK \<gamma> Ob A va" and EB: "evals_to G EOK \<gamma> Ob B vb"
      and OP: "\<And>ca cb. vrel \<gamma> Ob va ca \<Longrightarrow> vrel \<gamma> Ob vb cb \<Longrightarrow> \<exists>c. c_binop x ca cb = Some c \<and> vrel \<gamma> Ob v c"
  shows "evals_to G EOK \<gamma> Ob (EBin x A B) v"
  unfolding evals_to_def
proof (intro allI impI)
  fix r assume R: "EOK r"
  show "allv (ceval G r (EBin x A B)) (vrel \<gamma> Ob v)"
    by (simp only: ceval_in.simps bin_in_exact)
       (rule allv_image2[OF evals_toD[OF EA R] evals_toD[OF EB R]], use OP in auto)
qed

lemma evals_not:
  assumes EA: "evals_to G EOK \<gamma> Ob A (VS a)" and A3: "a \<in> {SUndef, SBoolV True, SBoolV False}"
  shows "evals_to G EOK \<gamma> Ob (ENot A) (un_sem UNot (VS a))"
  unfolding evals_to_def
proof (intro allI impI)
  fix r assume R: "EOK r"
  show "allv (ceval G r (ENot A)) (vrel \<gamma> Ob (un_sem UNot (VS a)))"
    unfolding ceval_in.simps by (rule allv_image[OF evals_toD[OF EA R]]) (use A3 in auto)
qed

lemma o_implies_or:
  assumes "a \<in> {SUndef, SBoolV True, SBoolV False}"
  shows "o_implies (VS a) vb = o_or (un_sem UNot (VS a)) vb"
proof (cases "\<exists>b. vb = VS (SBoolV b)")
  case True
  then obtain b where "vb = VS (SBoolV b)" by blast
  then show ?thesis using assms by (cases b) auto
next
  case False
  then show ?thesis using assms
    apply (cases vb)
    subgoal for x by (cases x) auto
    by auto
qed

lemma bool_ops3:
  assumes "va = VS a" "a \<in> {SUndef, SBoolV True, SBoolV False}"
  shows "un_sem UNot va = VS (case a of SBoolV b \<Rightarrow> SBoolV (\<not> b) | _ \<Rightarrow> SUndef)"
    and "(case a of SBoolV b \<Rightarrow> SBoolV (\<not> b) | _ \<Rightarrow> SUndef) \<in> {SUndef, SBoolV True, SBoolV False}"
  using assms by auto

lemma cmp_operands:
  assumes BT: "cmp_type Ta Tb = Some U" and TA: "val_ty M \<sigma> va Ta" and TB: "val_ty M \<sigma> vb Tb"
  obtains a b where "va = VS a" "vb = VS b"
    "((a = SUndef \<or> num_of a \<noteq> None) \<and> (b = SUndef \<or> num_of b \<noteq> None)) \<or>
     ((a = SUndef \<or> (\<exists>t. a = SStrV t)) \<and> (b = SUndef \<or> (\<exists>t. b = SStrV t)))"
proof -
  obtain s t where T: "Ta = TS s" "Tb = TS t"
      "(is_num s \<and> is_num t) \<or> (s = SPrim TString \<and> t = SPrim TString)"
    using BT by (cases "(Ta, Tb)" rule: cmp_type.cases) (auto split: if_splits)
  obtain a b where X: "va = VS a" "vb = VS b" "sval_ty M \<sigma> a s" "sval_ty M \<sigma> b t"
    using T TA TB by (cases va; cases vb) auto
  have "((a = SUndef \<or> num_of a \<noteq> None) \<and> (b = SUndef \<or> num_of b \<noteq> None)) \<or>
        ((a = SUndef \<or> (\<exists>t. a = SStrV t)) \<and> (b = SUndef \<or> (\<exists>t. b = SStrV t)))"
  proof (cases "is_num s \<and> is_num t")
    case True
    then show ?thesis using sval_ty_num X(3,4) by blast
  next
    case False
    then have "s = SPrim TString" "t = SPrim TString" using T(3) by auto
    then show ?thesis using sval_ty_str X(3,4) by blast
  qed
  then show ?thesis using that X(1,2) by blast
qed

lemma arith_operands:
  assumes BT: "arith_type Ta Tb = Some U" and TA: "val_ty M \<sigma> va Ta" and TB: "val_ty M \<sigma> vb Tb"
  obtains a b where "va = VS a" "vb = VS b" "a = SUndef \<or> num_of a \<noteq> None"
    "b = SUndef \<or> num_of b \<noteq> None"
proof -
  obtain s t u where T: "Ta = TS s" "Tb = TS t" "num_join s t = Some u"
    using BT by (cases "(Ta, Tb)" rule: arith_type.cases) auto
  obtain a b where X: "va = VS a" "vb = VS b" "sval_ty M \<sigma> a s" "sval_ty M \<sigma> b t"
    using T TA TB by (cases va; cases vb) auto
  have "a = SUndef \<or> num_of a \<noteq> None" "b = SUndef \<or> num_of b \<noteq> None"
    using sval_ty_num X(3,4) num_join_cases[OF T(3)] by blast+
  then show ?thesis using that X(1,2) by blast
qed

lemma bool_operands:
  assumes BT: "bool_type Ta Tb = Some U" and TA: "val_ty M \<sigma> va Ta" and TB: "val_ty M \<sigma> vb Tb"
  obtains a b where "va = VS a" "a \<in> {SUndef, SBoolV True, SBoolV False}"
    "vb = VS b" "b \<in> {SUndef, SBoolV True, SBoolV False}"
proof -
  have "Ta = TBool" "Tb = TBool" using BT by (simp_all add: bool_type_def split: if_splits)
  then show ?thesis using that vty_bool3 TA TB by metis
qed

lemma bin_rule:
  assumes INJ: "inj_on \<gamma> Ob" and GC: "gen_closed EOK"
      and EA: "evals_to G EOK \<gamma> Ob A va" and EB: "evals_to G EOK \<gamma> Ob B vb"
      and TA: "val_ty M \<sigma> va Ta" and TB: "val_ty M \<sigma> vb Tb" and BT: "binop_type op Ta Tb = Some U"
  shows "evals_to G EOK \<gamma> Ob (tr_bin op A B) (bin_sem op va vb)"
proof (cases op)
  case BAnd
  obtain a b where AB: "va = VS a" "a \<in> {SUndef, SBoolV True, SBoolV False}"
      "vb = VS b" "b \<in> {SUndef, SBoolV True, SBoolV False}"
    using bool_operands[of Ta Tb U M \<sigma> va vb] BT BAnd TA TB by auto
  show ?thesis unfolding BAnd tr_bin.simps bin_sem.simps
    by (rule evals_binop[OF EA EB]) (use bool_rel(1)[of \<gamma> Ob a _ b] AB in auto)
next
  case BOr
  obtain a b where AB: "va = VS a" "a \<in> {SUndef, SBoolV True, SBoolV False}"
      "vb = VS b" "b \<in> {SUndef, SBoolV True, SBoolV False}"
    using bool_operands[of Ta Tb U M \<sigma> va vb] BT BOr TA TB by auto
  show ?thesis unfolding BOr tr_bin.simps bin_sem.simps
    by (rule evals_binop[OF EA EB]) (use bool_rel(2)[of \<gamma> Ob a _ b] AB in auto)
next
  case BXor
  obtain a b where AB: "va = VS a" "a \<in> {SUndef, SBoolV True, SBoolV False}"
      "vb = VS b" "b \<in> {SUndef, SBoolV True, SBoolV False}"
    using bool_operands[of Ta Tb U M \<sigma> va vb] BT BXor TA TB by auto
  show ?thesis unfolding BXor tr_bin.simps bin_sem.simps
    by (rule evals_binop[OF EA EB]) (use bool_rel(3)[of \<gamma> Ob a _ b] AB in auto)
next
  case BImplies
  obtain a b where AB: "va = VS a" "a \<in> {SUndef, SBoolV True, SBoolV False}"
      "vb = VS b" "b \<in> {SUndef, SBoolV True, SBoolV False}"
    using bool_operands[of Ta Tb U M \<sigma> va vb] BT BImplies TA TB by auto
  define na where "na = (case a of SBoolV b \<Rightarrow> SBoolV (\<not> b) | _ \<Rightarrow> SUndef)"
  have NA: "un_sem UNot va = VS na" "na \<in> {SUndef, SBoolV True, SBoolV False}"
    using bool_ops3[OF AB(1,2)] by (simp_all add: na_def)
  have EN: "evals_to G EOK \<gamma> Ob (ENot A) (VS na)"
    using evals_not[of G EOK \<gamma> Ob A a] EA AB NA by simp
  have IMP: "bin_sem BImplies va vb = o_or (VS na) vb"
    using o_implies_or[OF AB(2)] AB(1) NA(1) by simp
  show ?thesis unfolding BImplies tr_bin.simps IMP
    by (rule evals_binop[OF EN EB]) (use bool_rel(2)[of \<gamma> Ob na _ b] AB NA in auto)
next
  case (BEq k)
  then show ?thesis using eq_rule[OF INJ GC EA EB TA TB] BT by simp
next
  case (BNeq k)
  have E: "evals_to G EOK \<gamma> Ob (tr_eq k A B) (VS (SBoolV (val_eq k va vb)))"
    using eq_rule[OF INJ GC EA EB TA TB] BT BNeq by simp
  show ?thesis
    unfolding evals_to_def BNeq tr_bin.simps
  proof (intro allI impI)
    fix r assume R: "EOK r"
    show "allv (ceval G r (ENot (tr_eq k A B))) (vrel \<gamma> Ob (bin_sem (BNeq k) va vb))"
      unfolding ceval_in.simps by (rule allv_image[OF evals_toD[OF E R]]) auto
  qed
next
  case BLt
  obtain a b where AB: "va = VS a" "vb = VS b"
      "((a = SUndef \<or> num_of a \<noteq> None) \<and> (b = SUndef \<or> num_of b \<noteq> None)) \<or>
       ((a = SUndef \<or> (\<exists>t. a = SStrV t)) \<and> (b = SUndef \<or> (\<exists>t. b = SStrV t)))"
    using cmp_operands[of Ta Tb U M \<sigma> va vb] BT BLt TA TB by auto
  show ?thesis unfolding BLt tr_bin.simps bin_sem.simps
    by (rule evals_binop[OF EA EB]) (use cmp_rel[of \<gamma> Ob a _ b _ CLt] AB in auto)
next
  case BLe
  obtain a b where AB: "va = VS a" "vb = VS b"
      "((a = SUndef \<or> num_of a \<noteq> None) \<and> (b = SUndef \<or> num_of b \<noteq> None)) \<or>
       ((a = SUndef \<or> (\<exists>t. a = SStrV t)) \<and> (b = SUndef \<or> (\<exists>t. b = SStrV t)))"
    using cmp_operands[of Ta Tb U M \<sigma> va vb] BT BLe TA TB by auto
  show ?thesis unfolding BLe tr_bin.simps bin_sem.simps
    by (rule evals_binop[OF EA EB]) (use cmp_rel[of \<gamma> Ob a _ b _ CLe] AB in auto)
next
  case BGt
  obtain a b where AB: "va = VS a" "vb = VS b"
      "((a = SUndef \<or> num_of a \<noteq> None) \<and> (b = SUndef \<or> num_of b \<noteq> None)) \<or>
       ((a = SUndef \<or> (\<exists>t. a = SStrV t)) \<and> (b = SUndef \<or> (\<exists>t. b = SStrV t)))"
    using cmp_operands[of Ta Tb U M \<sigma> va vb] BT BGt TA TB by auto
  show ?thesis unfolding BGt tr_bin.simps bin_sem.simps
    by (rule evals_binop[OF EA EB]) (use cmp_rel[of \<gamma> Ob a _ b _ CGt] AB in auto)
next
  case BGe
  obtain a b where AB: "va = VS a" "vb = VS b"
      "((a = SUndef \<or> num_of a \<noteq> None) \<and> (b = SUndef \<or> num_of b \<noteq> None)) \<or>
       ((a = SUndef \<or> (\<exists>t. a = SStrV t)) \<and> (b = SUndef \<or> (\<exists>t. b = SStrV t)))"
    using cmp_operands[of Ta Tb U M \<sigma> va vb] BT BGe TA TB by auto
  show ?thesis unfolding BGe tr_bin.simps bin_sem.simps
    by (rule evals_binop[OF EA EB]) (use cmp_rel[of \<gamma> Ob a _ b _ CGe] AB in auto)
next
  case BAdd
  obtain a b where AB: "va = VS a" "vb = VS b" "a = SUndef \<or> num_of a \<noteq> None"
      "b = SUndef \<or> num_of b \<noteq> None"
    using arith_operands[of Ta Tb U M \<sigma> va vb] BT BAdd TA TB by auto
  show ?thesis unfolding BAdd tr_bin.simps bin_sem.simps
    by (rule evals_binop[OF EA EB]) (use arith_rel[of \<gamma> Ob a _ b _ AAdd] AB in auto)
next
  case BSub
  obtain a b where AB: "va = VS a" "vb = VS b" "a = SUndef \<or> num_of a \<noteq> None"
      "b = SUndef \<or> num_of b \<noteq> None"
    using arith_operands[of Ta Tb U M \<sigma> va vb] BT BSub TA TB by auto
  show ?thesis unfolding BSub tr_bin.simps bin_sem.simps
    by (rule evals_binop[OF EA EB]) (use arith_rel[of \<gamma> Ob a _ b _ ASub] AB in auto)
next
  case BMul
  obtain a b where AB: "va = VS a" "vb = VS b" "a = SUndef \<or> num_of a \<noteq> None"
      "b = SUndef \<or> num_of b \<noteq> None"
    using arith_operands[of Ta Tb U M \<sigma> va vb] BT BMul TA TB by auto
  show ?thesis unfolding BMul tr_bin.simps bin_sem.simps
    by (rule evals_binop[OF EA EB]) (use arith_rel[of \<gamma> Ob a _ b _ AMul] AB in auto)
next
  case BDiv
  with BT have "Ta = TInt" "Tb = TInt" by (simp_all add: int_type_def split: if_splits)
  then show ?thesis using divmod_rule(1)[OF GC EA EB] TA TB BDiv by simp
next
  case BMod
  with BT have "Ta = TInt" "Tb = TInt" by (simp_all add: int_type_def split: if_splits)
  then show ?thesis using divmod_rule(2)[OF GC EA EB] TA TB BMod by simp
next
  case BIncludes
  with BT obtain k s t where T: "Ta = TC k s" "Tb = TS t"
    by (cases "(TBool, Ta, Tb)" rule: member_type.cases) auto
  have "val_ty M \<sigma> va (TC k s)" "val_ty M \<sigma> vb (TS t)" using TA TB T by simp_all
  then show ?thesis using member_rule[OF INJ GC EA EB, where op = op] BIncludes by blast
next
  case BExcludes
  with BT obtain k s t where T: "Ta = TC k s" "Tb = TS t"
    by (cases "(TBool, Ta, Tb)" rule: member_type.cases) auto
  have "val_ty M \<sigma> va (TC k s)" "val_ty M \<sigma> vb (TS t)" using TA TB T by simp_all
  then show ?thesis using member_rule[OF INJ GC EA EB, where op = op] BExcludes by blast
next
  case BCount
  with BT obtain k s t where T: "Ta = TC k s" "Tb = TS t"
    by (cases "(TInt, Ta, Tb)" rule: member_type.cases) auto
  have "val_ty M \<sigma> va (TC k s)" "val_ty M \<sigma> vb (TS t)" using TA TB T by simp_all
  then show ?thesis using member_rule[OF INJ GC EA EB, where op = op] BCount by blast
qed


subsection \<open>Iterators\<close>

lemma iter_rule_undef:
  "allv (ceval G r S) (\<lambda>c. c = CNull) \<Longrightarrow> allv (ceval G r (tr_iter it vx S P)) (\<lambda>c. c = CNull)"
  by (cases it) (auto intro!: allv_bindS)

text \<open>Filter-and-map over a list whose conditions are Boolean or \<open>null\<close>.\<close>

lemma comp_select:
  assumes "list_all2 (svrel \<gamma> Ob) xs ys"
  shows "list_all2 (\<lambda>x h. is_bool3 h \<and> (h = CBool True \<longleftrightarrow> Pr x)) xs hs \<Longrightarrow>
         \<exists>zs. c_comp_o (zip (map Some hs) (map Some ys)) = Some zs \<and> list_all2 (svrel \<gamma> Ob) (filter Pr xs) zs"
  using assms
proof (induction arbitrary: hs rule: list_all2_induct)
  case (Cons x xs y ys)
  obtain h hs' where H: "hs = h # hs'" "is_bool3 h" "h = CBool True \<longleftrightarrow> Pr x"
      "list_all2 (\<lambda>x h. is_bool3 h \<and> (h = CBool True \<longleftrightarrow> Pr x)) xs hs'"
    using Cons.prems by (cases hs) auto
  obtain zs where Z: "c_comp_o (zip (map Some hs') (map Some ys)) = Some zs"
      "list_all2 (svrel \<gamma> Ob) (filter Pr xs) zs"
    using Cons.IH[OF H(4)] by blast
  show ?case
    using H Z Cons.hyps(1) by (cases h rule: is_bool3.cases) auto
qed simp

lemma comp_all:
  "length ys = length hs \<Longrightarrow> c_comp_o (zip (map (\<lambda>_. Some (CBool True)) ys) (map Some hs)) = Some hs"
proof (induction ys arbitrary: hs)
  case (Cons y ys)
  then show ?case by (cases hs) auto
qed simp

lemma list_all2_mono_set:
  "list_all2 P xs ys \<Longrightarrow> (\<And>x y. x \<in> set xs \<Longrightarrow> P x y \<Longrightarrow> Q x y) \<Longrightarrow> list_all2 Q xs ys"
  by (auto simp: list_all2_conv_all_nth)

lemma iter_rule:
  assumes SRC: "allv (ceval G r S) (vrel \<gamma> Ob (VC k A))"
      and BODY: "\<And>x y. x \<in># A \<Longrightarrow> svrel \<gamma> Ob x y \<Longrightarrow> allv (ceval G (r(vx \<mapsto> y)) P) (vrel \<gamma> Ob (f x))"
      and FT: "\<forall>x\<in>#A. val_ty M \<sigma> (f x) Tb" and IT: "iter_type it k s Tb = Some U"
  shows "allv (ceval G r (tr_iter it vx S P)) (vrel \<gamma> Ob (iter_sem it k A f))"
proof -
  have BOOL: "is_bool3 h \<and> (h = CBool True \<longleftrightarrow> f x = OTrue)"
    if "x \<in># A" "vrel \<gamma> Ob (f x) h" "Tb = TBool" for x h
  proof -
    have "val_ty M \<sigma> (f x) TBool" using FT that(1,3) by simp
    then obtain a where "f x = VS a" "a \<in> {SUndef, SBoolV True, SBoolV False}"
      using vty_bool3 by blast
    then show ?thesis using that by auto
  qed
  have CF: "allv (ceval G (r(vx \<mapsto> y)) (coalesce_false P)) (\<lambda>h. h = CBool (f x = OTrue))"
    if "x \<in># A" "svrel \<gamma> Ob x y" "Tb = TBool" for x y
    unfolding ceval_coalesce_false
    by (rule allv_image[OF BODY[OF that(1,2)]]) (use BOOL[OF that(1) _ that(3)] in \<open>auto elim: is_bool3.elims\<close>)
  have NCF: "allv (ceval G (r(vx \<mapsto> y)) (ENot (coalesce_false P))) (\<lambda>h. h = CBool (f x \<noteq> OTrue))"
    if "x \<in># A" "svrel \<gamma> Ob x y" "Tb = TBool" for x y
    unfolding ceval_in.simps(6) by (rule allv_image[OF CF[OF that]]) auto
  have INNER: "allv (ceval G r (tr_iter it vx S P)) (vrel \<gamma> Ob (iter_sem it k A f))"
    if "\<And>xs ys. mset xs = A \<Longrightarrow> list_all2 (svrel \<gamma> Ob) xs ys \<Longrightarrow>
            allv (case CList ys of CNull \<Rightarrow> {Some CNull} | CList vs \<Rightarrow> Cont vs | _ \<Rightarrow> {None})
                 (vrel \<gamma> Ob (iter_sem it k A f))"
       and "ceval G r (tr_iter it vx S P) =
            bindS (ceval G r S) (\<lambda>lv. case lv of CNull \<Rightarrow> {Some CNull} | CList vs \<Rightarrow> Cont vs | _ \<Rightarrow> {None})"
    for Cont
    unfolding that(2)
  proof (rule allv_bindS[OF SRC])
    fix c assume "vrel \<gamma> Ob (VC k A) c"
    then obtain xs ys where "c = CList ys" "mset xs = A" "list_all2 (svrel \<gamma> Ob) xs ys"
      by (auto simp: mrel_def)
    then show "allv (case c of CNull \<Rightarrow> {Some CNull} | CList vs \<Rightarrow> Cont vs | _ \<Rightarrow> {None})
                    (vrel \<gamma> Ob (iter_sem it k A f))"
      using that(1) by simp
  qed
  have ZX: "x \<in># A" if "(x, y) \<in> set (zip xs ys)" "mset xs = A" for x y xs ys
    using in_zip_fst[OF that(1)] that(2) by auto
  have BZ: "allv (ceval G (r(vx \<mapsto> y)) P) (vrel \<gamma> Ob (f x))"
    if "(x, y) \<in> set (zip xs ys)" "mset xs = A" "list_all2 (svrel \<gamma> Ob) xs ys" for x y xs ys
    by (rule BODY[OF ZX[OF that(1,2)] list_all2_in_zip[OF that(3,1)]])
  show ?thesis
  proof (cases it)
    case ISelect
    with IT have TB: "Tb = TBool" by (cases "(it, k, s, Tb)" rule: iter_type.cases) auto
    show ?thesis
    proof (rule INNER)
      fix xs ys assume X: "mset xs = A" and L: "list_all2 (svrel \<gamma> Ob) xs ys"
      show "allv (case CList ys of CNull \<Rightarrow> {Some CNull}
                  | CList vs \<Rightarrow> (\<lambda>(ws, ps). map_option CList (c_comp_o (zip ws ps))) `
                      (seqS (map (\<lambda>v. ceval G (r(vx \<mapsto> v)) P) vs) \<times> seqS (map (\<lambda>v. {Some v}) vs))
                  | _ \<Rightarrow> {None})
                 (vrel \<gamma> Ob (iter_sem it k A f))"
        unfolding cval.case seqS_map_single[of ys "\<lambda>v. {Some v}" Some, OF refl] image_Times_single_right
        unfolding allv_image_iff
      proof
        fix ws assume W: "ws \<in> seqS (map (\<lambda>v. ceval G (r(vx \<mapsto> v)) P) ys)"
        obtain hs where H: "ws = map Some hs" "list_all2 (\<lambda>x h. vrel \<gamma> Ob (f x) h) xs hs"
        proof -
          have Q: "allv (ceval G (r(vx \<mapsto> y)) P) (vrel \<gamma> Ob (f x))"
            if "(x, y) \<in> set (zip xs ys)" for x y using BZ[OF that X L] .
          show thesis using seqS_allv[where Q="\<lambda>x. vrel \<gamma> Ob (f x)", OF W L Q] that by blast
        qed
        have "list_all2 (\<lambda>x h. is_bool3 h \<and> (h = CBool True \<longleftrightarrow> f x = OTrue)) xs hs"
        proof (rule list_all2_mono_set[OF H(2)])
          fix x h assume XS: "x \<in> set xs" and V: "vrel \<gamma> Ob (f x) h"
          have "x \<in># A" unfolding X[symmetric] using XS by simp
          then show "is_bool3 h \<and> (h = CBool True \<longleftrightarrow> f x = OTrue)" using BOOL[OF _ V TB] by blast
        qed
        then obtain zs where "c_comp_o (zip (map Some hs) (map Some ys)) = Some zs"
            "list_all2 (svrel \<gamma> Ob) (filter (\<lambda>x. f x = OTrue) xs) zs"
          using comp_select[OF L, where Pr = "\<lambda>x. f x = OTrue"] by blast
        then show "\<exists>y. (\<lambda>(ws, ps). map_option CList (c_comp_o (zip ws ps))) (ws, map Some ys) = Some y \<and>
                       vrel \<gamma> Ob (iter_sem it k A f) y"
          using H(1) ISelect X by (auto simp: mrel_def intro!: exI[where x = "filter (\<lambda>x. f x = OTrue) xs"])
      qed
    qed (simp add: ISelect cong: cval.case_cong)
  next
    case IReject
    with IT have TB: "Tb = TBool" by (cases "(it, k, s, Tb)" rule: iter_type.cases) auto
    show ?thesis
    proof (rule INNER)
      fix xs ys assume X: "mset xs = A" and L: "list_all2 (svrel \<gamma> Ob) xs ys"
      show "allv (case CList ys of CNull \<Rightarrow> {Some CNull}
                  | CList vs \<Rightarrow> (\<lambda>(ws, ps). map_option CList (c_comp_o (zip ws ps))) `
                      (seqS (map (\<lambda>v. ceval G (r(vx \<mapsto> v)) (ENot (coalesce_false P))) vs) \<times>
                       seqS (map (\<lambda>v. {Some v}) vs))
                  | _ \<Rightarrow> {None})
                 (vrel \<gamma> Ob (iter_sem it k A f))"
        unfolding cval.case seqS_map_single[of ys "\<lambda>v. {Some v}" Some, OF refl] image_Times_single_right
        unfolding allv_image_iff
      proof
        fix ws assume W: "ws \<in> seqS (map (\<lambda>v. ceval G (r(vx \<mapsto> v)) (ENot (coalesce_false P))) ys)"
        obtain hs where H: "ws = map Some hs" "list_all2 (\<lambda>x h. h = CBool (f x \<noteq> OTrue)) xs hs"
        proof -
          have Q: "allv (ceval G (r(vx \<mapsto> y)) (ENot (coalesce_false P))) (\<lambda>h. h = CBool (f x \<noteq> OTrue))"
            if "(x, y) \<in> set (zip xs ys)" for x y by (rule NCF[OF ZX[OF that X] list_all2_in_zip[OF L that] TB])
          show thesis using seqS_allv[where Q="\<lambda>x h. h = CBool (f x \<noteq> OTrue)", OF W L Q] that by blast
        qed
        have "list_all2 (\<lambda>x h. is_bool3 h \<and> (h = CBool True \<longleftrightarrow> f x \<noteq> OTrue)) xs hs"
          by (rule list_all2_mono[OF H(2)]) auto
        then obtain zs where "c_comp_o (zip (map Some hs) (map Some ys)) = Some zs"
            "list_all2 (svrel \<gamma> Ob) (filter (\<lambda>x. f x \<noteq> OTrue) xs) zs"
          using comp_select[OF L, where Pr = "\<lambda>x. f x \<noteq> OTrue"] by blast
        then show "\<exists>y. (\<lambda>(ws, ps). map_option CList (c_comp_o (zip ws ps))) (ws, map Some ys) = Some y \<and>
                       vrel \<gamma> Ob (iter_sem it k A f) y"
          using H(1) IReject X by (auto simp: mrel_def intro!: exI[where x = "filter (\<lambda>x. f x \<noteq> OTrue) xs"])
      qed
    qed (simp add: IReject cong: cval.case_cong)
  next
    case ICollect
    with IT obtain t where TB: "Tb = TS t" by (cases "(it, k, s, Tb)" rule: iter_type.cases) auto
    show ?thesis
    proof (rule INNER)
      fix xs ys assume X: "mset xs = A" and L: "list_all2 (svrel \<gamma> Ob) xs ys"
      show "allv (case CList ys of CNull \<Rightarrow> {Some CNull}
                  | CList vs \<Rightarrow> (\<lambda>(ws, ps). map_option CList (c_comp_o (zip ws ps))) `
                      (seqS (map (\<lambda>v. {Some (CBool True)}) vs) \<times> seqS (map (\<lambda>v. ceval G (r(vx \<mapsto> v)) P) vs))
                  | _ \<Rightarrow> {None})
                 (vrel \<gamma> Ob (iter_sem it k A f))"
        unfolding cval.case seqS_map_single[of ys "\<lambda>v. {Some (CBool True)}" "\<lambda>_. Some (CBool True)", OF refl]
                  image_Times_single_left
        unfolding allv_image_iff
      proof
        fix ps assume W: "ps \<in> seqS (map (\<lambda>v. ceval G (r(vx \<mapsto> v)) P) ys)"
        obtain hs where H: "ps = map Some hs" "list_all2 (\<lambda>x h. vrel \<gamma> Ob (f x) h) xs hs"
        proof -
          have Q: "allv (ceval G (r(vx \<mapsto> y)) P) (vrel \<gamma> Ob (f x))"
            if "(x, y) \<in> set (zip xs ys)" for x y using BZ[OF that X L] .
          show thesis using seqS_allv[where Q="\<lambda>x. vrel \<gamma> Ob (f x)", OF W L Q] that by blast
        qed
        have LEN: "length ys = length hs" using list_all2_lengthD[OF L] list_all2_lengthD[OF H(2)] by simp
        have "list_all2 (svrel \<gamma> Ob) (map (to_sval \<circ> f) xs) hs"
        proof -
          have "list_all2 (\<lambda>x h. svrel \<gamma> Ob ((to_sval \<circ> f) x) h) xs hs"
          proof (rule list_all2_mono_set[OF H(2)])
            fix x h assume XS: "x \<in> set xs" and V: "vrel \<gamma> Ob (f x) h"
            have "x \<in># A" unfolding X[symmetric] using XS by simp
            then have "val_ty M \<sigma> (f x) (TS t)" using FT TB by simp
            then obtain sv where "f x = VS sv" using vty_scalar by blast
            then show "svrel \<gamma> Ob ((to_sval \<circ> f) x) h" using V by simp
          qed
          then show ?thesis by (simp add: list_all2_map1)
        qed
        then show "\<exists>y. (\<lambda>(ws, ps). map_option CList (c_comp_o (zip ws ps)))
                         (map (\<lambda>_. Some (CBool True)) ys, ps) = Some y \<and> vrel \<gamma> Ob (iter_sem it k A f) y"
          using H(1) ICollect X comp_all[OF LEN]
          by (auto simp: mrel_def intro!: exI[where x = "map (to_sval \<circ> f) xs"])
      qed
    qed (simp add: ICollect cong: cval.case_cong)
  next
    case IForAll
    with IT have TB: "Tb = TBool" by (cases "(it, k, s, Tb)" rule: iter_type.cases) auto
    show ?thesis
    proof (rule INNER)
      fix xs ys assume X: "mset xs = A" and L: "list_all2 (svrel \<gamma> Ob) xs ys"
      show "allv (case CList ys of CNull \<Rightarrow> {Some CNull}
                  | CList vs \<Rightarrow> (\<lambda>os. Option.bind (those os) (c_quant QAll)) `
                      seqS (map (\<lambda>v. ceval G (r(vx \<mapsto> v)) (coalesce_false P)) vs)
                  | _ \<Rightarrow> {None})
                 (vrel \<gamma> Ob (iter_sem it k A f))"
        unfolding cval.case allv_image_iff
      proof
        fix ws assume W: "ws \<in> seqS (map (\<lambda>v. ceval G (r(vx \<mapsto> v)) (coalesce_false P)) ys)"
        obtain hs where H: "ws = map Some hs" "list_all2 (\<lambda>x h. h = CBool (f x = OTrue)) xs hs"
        proof -
          have Q: "allv (ceval G (r(vx \<mapsto> y)) (coalesce_false P)) (\<lambda>h. h = CBool (f x = OTrue))"
            if "(x, y) \<in> set (zip xs ys)" for x y by (rule CF[OF ZX[OF that X] list_all2_in_zip[OF L that] TB])
          show thesis using seqS_allv[where Q="\<lambda>x h. h = CBool (f x = OTrue)", OF W L Q] that by blast
        qed
        have HS: "hs = map (\<lambda>x. CBool (f x = OTrue)) xs" by (rule list_all2_eq_map[OF H(2)])
        have "those (map Some hs) = Some hs" by (induction hs) auto
        then show "\<exists>y. Option.bind (those ws) (c_quant QAll) = Some y \<and> vrel \<gamma> Ob (iter_sem it k A f) y"
          using H(1) HS IForAll X c_quant_bools(1)[of "\<lambda>x. f x = OTrue" xs] by auto
      qed
    qed (simp add: IForAll cong: cval.case_cong)
  next
    case IExists
    with IT have TB: "Tb = TBool" by (cases "(it, k, s, Tb)" rule: iter_type.cases) auto
    show ?thesis
    proof (rule INNER)
      fix xs ys assume X: "mset xs = A" and L: "list_all2 (svrel \<gamma> Ob) xs ys"
      show "allv (case CList ys of CNull \<Rightarrow> {Some CNull}
                  | CList vs \<Rightarrow> (\<lambda>os. Option.bind (those os) (c_quant QAny)) `
                      seqS (map (\<lambda>v. ceval G (r(vx \<mapsto> v)) (coalesce_false P)) vs)
                  | _ \<Rightarrow> {None})
                 (vrel \<gamma> Ob (iter_sem it k A f))"
        unfolding cval.case allv_image_iff
      proof
        fix ws assume W: "ws \<in> seqS (map (\<lambda>v. ceval G (r(vx \<mapsto> v)) (coalesce_false P)) ys)"
        obtain hs where H: "ws = map Some hs" "list_all2 (\<lambda>x h. h = CBool (f x = OTrue)) xs hs"
        proof -
          have Q: "allv (ceval G (r(vx \<mapsto> y)) (coalesce_false P)) (\<lambda>h. h = CBool (f x = OTrue))"
            if "(x, y) \<in> set (zip xs ys)" for x y by (rule CF[OF ZX[OF that X] list_all2_in_zip[OF L that] TB])
          show thesis using seqS_allv[where Q="\<lambda>x h. h = CBool (f x = OTrue)", OF W L Q] that by blast
        qed
        have HS: "hs = map (\<lambda>x. CBool (f x = OTrue)) xs" by (rule list_all2_eq_map[OF H(2)])
        have "those (map Some hs) = Some hs" by (induction hs) auto
        then show "\<exists>y. Option.bind (those ws) (c_quant QAny) = Some y \<and> vrel \<gamma> Ob (iter_sem it k A f) y"
          using H(1) HS IExists X c_quant_bools(2)[of "\<lambda>x. f x = OTrue" xs] by auto
      qed
    qed (simp add: IExists cong: cval.case_cong)
  qed
qed

end
