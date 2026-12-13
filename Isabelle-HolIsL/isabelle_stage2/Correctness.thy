theory Correctness
  imports NavigationRule
begin

section \<open>Correctness of the expression translation\<close>

text \<open>
  Assumptions: a well-formed class model \<open>M\<close>, a state \<open>\<sigma>\<close> that conforms to
  it, a property graph \<open>G\<close> that represents \<open>\<sigma>\<close> under the representation
  specification \<open>\<Sigma>\<close> and the object-to-node map \<open>\<gamma>\<close>.

  Statement: for every well-typed OCL expression \<open>e\<close> and every Cypher record
  \<open>r\<close> that simulates the OCL environment (\<open>env_ok\<close>), every outcome of the
  Cypher expression \<open>tr \<Sigma> M e\<close> under Cypher's nondeterministic semantics is
  a value (no error) that corresponds (\<open>vrel\<close>) to the OCL value of \<open>e\<close> on the
  object model.  The lists that Cypher builds from bags may come in any
  order, independently at every place; \<open>vrel\<close> relates a bag to all of them.
\<close>

lemma env_ok_closed: "gen_closed (env_ok M \<sigma> \<gamma> Cs s \<rho>)"
  unfolding gen_closed_def using env_ok_gen by blast

text \<open>The case expression of the conditional, for a three-valued condition.\<close>

lemma if_case_allv:
  assumes RC: "r gC = Some cc"
      and B: "cc = CNull \<or> cc = CBool True \<or> cc = CBool False"
      and N: "cc = CNull \<Longrightarrow> P CNull"
      and T: "cc = CBool True \<Longrightarrow> allv (ceval G r t) P"
      and F: "cc = CBool False \<Longrightarrow> allv (ceval G r f) P"
  shows "allv (ceval G r (ECase [(EIsNull (EVar gC), ENullE), (EVar gC, t)] (Some f))) P"
proof (rule allv_case, goal_cases)
  case (1 cs vs dv)
  then obtain v2 where CS: "cs = [Some (CBool (cc = CNull)), Some cc]" and VS: "vs = [Some CNull, v2]"
      and V2: "v2 \<in> ceval G r t" and DV: "dv \<in> (case Some f of None \<Rightarrow> {Some CNull} | Some e \<Rightarrow> ceval G r e)"
    using RC by (auto simp: list_all2_Cons2)
  from B show ?case
  proof (elim disjE)
    assume "cc = CNull" then show ?thesis using CS VS N by simp
  next
    assume C: "cc = CBool True"
    then show ?thesis using CS VS V2 T[OF C] by (auto simp: allv_def)
  next
    assume C: "cc = CBool False"
    then show ?thesis using CS VS DV F[OF C] by (auto simp: allv_def)
  qed
qed

theorem tr_correct:
  assumes WF: "model_wf M" and SC: "state_conforms M \<sigma>" and REP: "represents \<Sigma> M \<sigma> \<gamma> G"
      and SELF: "is_instance M \<sigma> s C"
  shows "typeof M C \<Gamma> e = Some T \<Longrightarrow> env_ty M \<sigma> \<Gamma> \<rho> \<Longrightarrow> set (ext_classes e) \<subseteq> set Cs \<Longrightarrow>
         evals_to G (env_ok M \<sigma> \<gamma> Cs s \<rho>) \<gamma> (set (obj_ids \<sigma>)) (tr \<Sigma> M e) (oeval M \<sigma> s \<rho> e)"
proof (induction e arbitrary: \<Gamma> \<rho> T)
    case (OBoolLit b)
    then show ?case by (simp add: evals_to_def)
  next
    case (OIntLit i)
    then show ?case by (simp add: evals_to_def)
  next
    case (ORealLit x)
    then show ?case by (simp add: evals_to_def)
  next
    case (OStrLit x)
    then show ?case by (simp add: evals_to_def)
  next
    case OSelf
    then show ?case using is_instance_in_ids[OF SELF] by (simp add: evals_to_def env_ok_def)
  next
    case (OVar x)
    then obtain v where "\<rho> x = Some v" by (auto simp: env_ty_def)
    then show ?case by (auto simp: evals_to_def env_ok_def)
  next
    case (OLet x T0 e b)
    from OLet.prems(1) obtain T' where TE: "typeof M C \<Gamma> e = Some T'" and CF: "conf M T' T0"
        and TB: "typeof M C (\<Gamma>(x \<mapsto> T0)) b = Some T"
      by (auto split: option.splits if_splits)
    have EC: "set (ext_classes e) \<subseteq> set Cs" "set (ext_classes b) \<subseteq> set Cs" using OLet.prems(3) by auto
    let ?v = "oeval M \<sigma> s \<rho> e"
    have VT: "val_ty M \<sigma> ?v T0" using val_ty_conf[OF oeval_ty[OF WF SC SELF TE OLet.prems(2)] CF] .
    have EV: "evals_to G (env_ok M \<sigma> \<gamma> Cs s \<rho>) \<gamma> (set (obj_ids \<sigma>)) (tr \<Sigma> M e) ?v"
      using OLet.IH(1)[OF TE OLet.prems(2) EC(1)] .
    have EB: "evals_to G (env_ok M \<sigma> \<gamma> Cs s (\<rho>(x \<mapsto> ?v))) \<gamma> (set (obj_ids \<sigma>)) (tr \<Sigma> M b) (oeval M \<sigma> s (\<rho>(x \<mapsto> ?v)) b)"
      using OLet.IH(2)[OF TB env_ty_upd[OF OLet.prems(2) VT] EC(2)] .
    show ?case
      unfolding evals_to_def
    proof (intro allI impI)
      fix r assume R: "env_ok M \<sigma> \<gamma> Cs s \<rho> r"
      show "allv (ceval G r (tr \<Sigma> M (OLet x T0 e b))) (vrel \<gamma> (set (obj_ids \<sigma>)) (oeval M \<sigma> s \<rho> (OLet x T0 e b)))"
        unfolding tr.simps ceval_bind oeval.simps
      proof (rule allv_bindS[OF evals_toD[OF EV R]])
        fix c assume "vrel \<gamma> (set (obj_ids \<sigma>)) ?v c"
        then have "env_ok M \<sigma> \<gamma> Cs s (\<rho>(x \<mapsto> ?v)) (r(vn x \<mapsto> c))" using env_ok_var[OF R] by blast
        then show "allv (ceval G (r(vn x \<mapsto> c)) (tr \<Sigma> M b)) (vrel \<gamma> (set (obj_ids \<sigma>)) (oeval M \<sigma> s (\<rho>(x \<mapsto> ?v)) b))"
          by (rule evals_toD[OF EB])
      qed
    qed
  next
    case (OIf c t f)
    from OIf.prems(1) obtain T1 T2 where TC: "typeof M C \<Gamma> c = Some TBool"
        and T1: "typeof M C \<Gamma> t = Some T1" and T2: "typeof M C \<Gamma> f = Some T2"
      by (auto split: option.splits otype.splits stype.splits ptype.splits)
    have EC: "set (ext_classes c) \<subseteq> set Cs" "set (ext_classes t) \<subseteq> set Cs" "set (ext_classes f) \<subseteq> set Cs"
      using OIf.prems(3) by auto
    have EVC: "evals_to G (env_ok M \<sigma> \<gamma> Cs s \<rho>) \<gamma> (set (obj_ids \<sigma>)) (tr \<Sigma> M c) (oeval M \<sigma> s \<rho> c)"
      using OIf.IH(1)[OF TC OIf.prems(2) EC(1)] .
    have EVT: "evals_to G (env_ok M \<sigma> \<gamma> Cs s \<rho>) \<gamma> (set (obj_ids \<sigma>)) (tr \<Sigma> M t) (oeval M \<sigma> s \<rho> t)"
      using OIf.IH(2)[OF T1 OIf.prems(2) EC(2)] .
    have EVF: "evals_to G (env_ok M \<sigma> \<gamma> Cs s \<rho>) \<gamma> (set (obj_ids \<sigma>)) (tr \<Sigma> M f) (oeval M \<sigma> s \<rho> f)"
      using OIf.IH(3)[OF T2 OIf.prems(2) EC(3)] .
    obtain a where A: "oeval M \<sigma> s \<rho> c = VS a" "a \<in> {SUndef, SBoolV True, SBoolV False}"
      using vty_bool3 oeval_ty[OF WF SC SELF TC OIf.prems(2)] by blast
    show ?case
      unfolding evals_to_def
    proof (intro allI impI)
      fix r assume R: "env_ok M \<sigma> \<gamma> Cs s \<rho> r"
      have R1: "env_ok M \<sigma> \<gamma> Cs s \<rho> (r(gC \<mapsto> cc))" for cc by (rule env_ok_gen[OF R]) simp
      show "allv (ceval G r (tr \<Sigma> M (OIf c t f))) (vrel \<gamma> (set (obj_ids \<sigma>)) (oeval M \<sigma> s \<rho> (OIf c t f)))"
        unfolding tr.simps ceval_bind
      proof (rule allv_bindS[OF evals_toD[OF EVC R]])
        fix cc assume CC: "vrel \<gamma> (set (obj_ids \<sigma>)) (oeval M \<sigma> s \<rho> c) cc"
        show "allv (ceval G (r(gC \<mapsto> cc)) (ECase [(EIsNull (EVar gC), ENullE), (EVar gC, tr \<Sigma> M t)] (Some (tr \<Sigma> M f))))
                (vrel \<gamma> (set (obj_ids \<sigma>)) (oeval M \<sigma> s \<rho> (OIf c t f)))"
        proof (rule if_case_allv[where cc = cc])
          show "(r(gC \<mapsto> cc)) gC = Some cc" by simp
          show "cc = CNull \<or> cc = CBool True \<or> cc = CBool False" using A CC by auto
          show "vrel \<gamma> (set (obj_ids \<sigma>)) (oeval M \<sigma> s \<rho> (OIf c t f)) CNull" if "cc = CNull"
            using A CC that by auto
          show "allv (ceval G (r(gC \<mapsto> cc)) (tr \<Sigma> M t)) (vrel \<gamma> (set (obj_ids \<sigma>)) (oeval M \<sigma> s \<rho> (OIf c t f)))"
            if "cc = CBool True"
          proof -
            have OE: "oeval M \<sigma> s \<rho> (OIf c t f) = oeval M \<sigma> s \<rho> t" using A CC that by auto
            show ?thesis unfolding OE by (rule evals_toD[OF EVT R1])
          qed
          show "allv (ceval G (r(gC \<mapsto> cc)) (tr \<Sigma> M f)) (vrel \<gamma> (set (obj_ids \<sigma>)) (oeval M \<sigma> s \<rho> (OIf c t f)))"
            if "cc = CBool False"
          proof -
            have OE: "oeval M \<sigma> s \<rho> (OIf c t f) = oeval M \<sigma> s \<rho> f" using A CC that by auto
            show ?thesis unfolding OE by (rule evals_toD[OF EVF R1])
          qed
        qed
      qed
    qed
  next
    case (OAttr e ak)
    from OAttr.prems(1) obtain cl dd where TE: "typeof M C \<Gamma> e = Some (TS (SClass cl))"
        and FA: "find_attr M ak = Some dd" and SUB: "subclass_of M cl (ad_owner dd)"
      by (auto split: option.splits otype.splits stype.splits if_splits)
    have EV: "evals_to G (env_ok M \<sigma> \<gamma> Cs s \<rho>) \<gamma> (set (obj_ids \<sigma>)) (tr \<Sigma> M e) (oeval M \<sigma> s \<rho> e)"
      using OAttr.IH[OF TE OAttr.prems(2)] OAttr.prems(3) by simp
    show ?case
      unfolding evals_to_def
    proof (intro allI impI)
      fix r assume R: "env_ok M \<sigma> \<gamma> Cs s \<rho> r"
      show "allv (ceval G r (tr \<Sigma> M (OAttr e ak))) (vrel \<gamma> (set (obj_ids \<sigma>)) (oeval M \<sigma> s \<rho> (OAttr e ak)))"
        using attr_rule[OF REP FA SUB evals_toD[OF EV R] oeval_ty[OF WF SC SELF TE OAttr.prems(2)]]
        by simp
    qed
  next
    case (ONav e A d)
    from ONav.prems(1) obtain cl ad where TE: "typeof M C \<Gamma> e = Some (TS (SClass cl))"
        and FA: "find_assoc M A = Some ad"
      by (auto split: option.splits otype.splits stype.splits if_splits)
    have EV: "evals_to G (env_ok M \<sigma> \<gamma> Cs s \<rho>) \<gamma> (set (obj_ids \<sigma>)) (tr \<Sigma> M e) (oeval M \<sigma> s \<rho> e)"
      using ONav.IH[OF TE ONav.prems(2)] ONav.prems(3) by simp
    show ?case
      unfolding evals_to_def
    proof (intro allI impI)
      fix r assume R: "env_ok M \<sigma> \<gamma> Cs s \<rho> r"
      have RT: "r gT = None" using R by (simp add: env_ok_def)
      show "allv (ceval G r (tr \<Sigma> M (ONav e A d))) (vrel \<gamma> (set (obj_ids \<sigma>)) (oeval M \<sigma> s \<rho> (ONav e A d)))"
        using nav_rule[where r = r and d = d, OF REP SC FA RT evals_toD[OF EV R]
                       oeval_ty[OF WF SC SELF TE ONav.prems(2)]] FA
        by simp
    qed
  next
    case (OAllInstances c)
    then have "c \<in> set Cs" by simp
    then show ?case by (auto simp: evals_to_def env_ok_def)
  next
    case (OUn op e)
    from OUn.prems(1) obtain T' where TE: "typeof M C \<Gamma> e = Some T'" and UT: "unop_type op T' = Some T"
      by (auto split: option.splits)
    have EV: "evals_to G (env_ok M \<sigma> \<gamma> Cs s \<rho>) \<gamma> (set (obj_ids \<sigma>)) (tr \<Sigma> M e) (oeval M \<sigma> s \<rho> e)"
      using OUn.IH[OF TE OUn.prems(2)] OUn.prems(3) by simp
    show ?case
      unfolding evals_to_def
    proof (intro allI impI)
      fix r assume R: "env_ok M \<sigma> \<gamma> Cs s \<rho> r"
      show "allv (ceval G r (tr \<Sigma> M (OUn op e))) (vrel \<gamma> (set (obj_ids \<sigma>)) (oeval M \<sigma> s \<rho> (OUn op e)))"
        using un_rule[OF evals_toD[OF EV R] oeval_ty[OF WF SC SELF TE OUn.prems(2)] UT] by simp
    qed
  next
    case (OBin op a b)
    from OBin.prems(1) obtain Ta Tb where TA: "typeof M C \<Gamma> a = Some Ta"
        and TB: "typeof M C \<Gamma> b = Some Tb" and BT: "binop_type op Ta Tb = Some T"
      by (auto split: option.splits)
    have EC: "set (ext_classes a) \<subseteq> set Cs" "set (ext_classes b) \<subseteq> set Cs" using OBin.prems(3) by auto
    show ?case
      using bin_rule[OF rep_inj[OF REP] env_ok_closed OBin.IH(1)[OF TA OBin.prems(2) EC(1)]
                     OBin.IH(2)[OF TB OBin.prems(2) EC(2)]
                     oeval_ty[OF WF SC SELF TA OBin.prems(2)] oeval_ty[OF WF SC SELF TB OBin.prems(2)] BT]
      by simp
  next
    case (OIter it src x body)
    from OIter.prems(1) obtain k st Tb where TS: "typeof M C \<Gamma> src = Some (TC k st)"
        and TB: "typeof M C (\<Gamma>(x \<mapsto> TS st)) body = Some Tb"
        and IT: "iter_type it k st Tb = Some T"
      by (auto split: option.splits otype.splits)
    have EC: "set (ext_classes src) \<subseteq> set Cs" "set (ext_classes body) \<subseteq> set Cs"
      using OIter.prems(3) by auto
    have EVS: "evals_to G (env_ok M \<sigma> \<gamma> Cs s \<rho>) \<gamma> (set (obj_ids \<sigma>)) (tr \<Sigma> M src) (oeval M \<sigma> s \<rho> src)"
      using OIter.IH(1)[OF TS OIter.prems(2) EC(1)] .
    have VS: "val_ty M \<sigma> (oeval M \<sigma> s \<rho> src) (TC k st)" using oeval_ty[OF WF SC SELF TS OIter.prems(2)] .
    define f where "f v = oeval M \<sigma> s (\<rho>(x \<mapsto> VS v)) body" for v
    show ?case
      unfolding evals_to_def
    proof (intro allI impI)
      fix r assume R: "env_ok M \<sigma> \<gamma> Cs s \<rho> r"
      have SRC: "allv (ceval G r (tr \<Sigma> M src)) (vrel \<gamma> (set (obj_ids \<sigma>)) (oeval M \<sigma> s \<rho> src))"
        using evals_toD[OF EVS R] .
      have "oeval M \<sigma> s \<rho> src = Undef \<or> (\<exists>A. oeval M \<sigma> s \<rho> src = VC k A \<and> (\<forall>v\<in>#A. sval_ty M \<sigma> v st))"
        using vty_coll[OF VS] .
      then show "allv (ceval G r (tr \<Sigma> M (OIter it src x body)))
                      (vrel \<gamma> (set (obj_ids \<sigma>)) (oeval M \<sigma> s \<rho> (OIter it src x body)))"
      proof (elim disjE exE conjE)
        assume U: "oeval M \<sigma> s \<rho> src = Undef"
        have "allv (ceval G r (tr \<Sigma> M src)) (\<lambda>c. c = CNull)"
          using SRC U by (simp add: allv_def)
        then have "allv (ceval G r (tr_iter it (vn x) (tr \<Sigma> M src) (tr \<Sigma> M body))) (\<lambda>c. c = CNull)"
          by (rule iter_rule_undef)
        then show ?thesis using U by (simp add: allv_def)
      next
        fix A assume VA: "oeval M \<sigma> s \<rho> src = VC k A" and EL: "\<forall>v\<in>#A. sval_ty M \<sigma> v st"
        have SRC': "allv (ceval G r (tr \<Sigma> M src)) (vrel \<gamma> (set (obj_ids \<sigma>)) (VC k A))"
          using SRC VA by simp
        have BODY: "allv (ceval G (r(vn x \<mapsto> y)) (tr \<Sigma> M body)) (vrel \<gamma> (set (obj_ids \<sigma>)) (f x'))"
          if XA: "x' \<in># A" and SV: "svrel \<gamma> (set (obj_ids \<sigma>)) x' y" for x' y
        proof -
          have ET: "env_ty M \<sigma> (\<Gamma>(x \<mapsto> TS st)) (\<rho>(x \<mapsto> VS x'))"
            using env_ty_upd[OF OIter.prems(2)] EL XA by simp
          have ENV: "env_ok M \<sigma> \<gamma> Cs s (\<rho>(x \<mapsto> VS x')) (r(vn x \<mapsto> y))"
            using env_ok_var[OF R] SV by simp
          show ?thesis unfolding f_def by (rule evals_toD[OF OIter.IH(2)[OF TB ET EC(2)] ENV])
        qed
        have FT: "\<forall>x'\<in>#A. val_ty M \<sigma> (f x') Tb"
        proof
          fix x' assume "x' \<in># A"
          then have "env_ty M \<sigma> (\<Gamma>(x \<mapsto> TS st)) (\<rho>(x \<mapsto> VS x'))"
            using env_ty_upd[OF OIter.prems(2)] EL by simp
          then show "val_ty M \<sigma> (f x') Tb" using oeval_ty[OF WF SC SELF TB] by (simp add: f_def)
        qed
        have "allv (ceval G r (tr_iter it (vn x) (tr \<Sigma> M src) (tr \<Sigma> M body)))
                   (vrel \<gamma> (set (obj_ids \<sigma>)) (iter_sem it k A f))"
          by (rule iter_rule[OF SRC' BODY FT IT])
        then show ?thesis using VA by (simp add: f_def[abs_def])
      qed
    qed
qed

text \<open>The violation condition of an invariant, evaluated on a record that
  binds \<open>self\<close> to the node of the object and the extent variables to some
  enumeration of the extents: its only outcome is the Boolean
  \<open>body \<noteq> true\<close>, whatever orders Cypher chooses.\<close>

corollary inv_condition_correct:
  assumes WF: "model_wf M" and SC: "state_conforms M \<sigma>" and REP: "represents \<Sigma> M \<sigma> \<gamma> G"
      and WT: "inv_wf M I" and INST: "is_instance M \<sigma> ob (inv_ctx I)"
      and EC: "set (ext_classes (inv_body I)) \<subseteq> set Cs"
      and ENV: "env_ok M \<sigma> \<gamma> Cs ob Map.empty r"
  shows "ceval G r (ENot (coalesce_false (tr \<Sigma> M (inv_body I)))) =
         {Some (CBool (oeval M \<sigma> ob Map.empty (inv_body I) \<noteq> OTrue))}"
proof -
  have T: "typeof M (inv_ctx I) Map.empty (inv_body I) = Some TBool" using WT by (simp add: inv_wf_def)
  have E0: "env_ty M \<sigma> Map.empty Map.empty" by (simp add: env_ty_def)
  have C: "allv (ceval G r (tr \<Sigma> M (inv_body I))) (vrel \<gamma> (set (obj_ids \<sigma>)) (oeval M \<sigma> ob Map.empty (inv_body I)))"
    using evals_toD[OF tr_correct[OF WF SC REP INST T E0 EC] ENV] .
  obtain a where A: "oeval M \<sigma> ob Map.empty (inv_body I) = VS a" "a \<in> {SUndef, SBoolV True, SBoolV False}"
    using vty_bool3 oeval_ty[OF WF SC INST T E0] by blast
  have "allv (ceval G r (ENot (coalesce_false (tr \<Sigma> M (inv_body I)))))
             (\<lambda>c. c = CBool (oeval M \<sigma> ob Map.empty (inv_body I) \<noteq> OTrue))"
    unfolding ceval_in.simps(6) ceval_coalesce_false image_image
    by (rule allv_image[OF C]) (use A in auto)
  then show ?thesis by (rule allv_eq_single) (rule ceval_in_ne)
qed

end
