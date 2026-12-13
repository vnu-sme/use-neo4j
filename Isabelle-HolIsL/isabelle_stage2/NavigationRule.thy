theory NavigationRule
  imports OperatorRules
begin

section \<open>Correctness of the attribute and navigation rules\<close>

text \<open>
  These are the rules that read the graph.  Their correctness depends on
  the representation relation \<open>represents\<close> only (R1--R4), not on how the
  graph was built.
\<close>

subsection \<open>Facts about represented graphs\<close>

lemma rep_inj: "represents \<Sigma> M \<sigma> \<gamma> G \<Longrightarrow> inj_on \<gamma> (set (obj_ids \<sigma>))"
  by (simp add: represents_def)

lemma rep_distinct: "represents \<Sigma> M \<sigma> \<gamma> G \<Longrightarrow> distinct (pg_nodes G)"
  by (simp add: represents_def)

lemma rep_nodes: "represents \<Sigma> M \<sigma> \<gamma> G \<Longrightarrow> set (pg_nodes G) = \<gamma> ` set (obj_ids \<sigma>)"
  unfolding represents_def using mset_eq_setD[of "pg_nodes G" "map \<gamma> (obj_ids \<sigma>)"] by simp

lemma rep_rel_pairs:
  assumes REP: "represents \<Sigma> M \<sigma> \<gamma> G" and FA: "find_assoc M A = Some ad"
  shows "rel_pairs G (rs_rel_type \<Sigma> A) = link_pairs \<Sigma> \<gamma> \<sigma> A"
proof -
  have AM: "A \<in> set (map as_name (m_assocs M))" using find_assoc_Some[OF FA] by force
  then show ?thesis using REP unfolding represents_def by blast
qed

lemma link_ends_ids:
  assumes SC: "state_conforms M \<sigma>" and LK: "lk \<in> set (st_links \<sigma>)"
  shows "lnear d lk \<in> set (obj_ids \<sigma>)" and "lfar d lk \<in> set (obj_ids \<sigma>)"
proof -
  obtain A l r where L: "lk = (A, l, r)" by (cases lk) blast
  have LK': "(A, l, r) \<in> set (st_links \<sigma>)" using LK L by simp
  obtain ad :: assoc_decl where "is_instance M \<sigma> l (ae_class (as_left ad))" "is_instance M \<sigma> r (ae_class (as_right ad))"
    using state_conforms_link[OF SC LK'] by blast
  then have "l \<in> set (obj_ids \<sigma>)" "r \<in> set (obj_ids \<sigma>)" by (auto dest: is_instance_in_ids)
  then show "lnear d lk \<in> set (obj_ids \<sigma>)" "lfar d lk \<in> set (obj_ids \<sigma>)"
    using L by (cases d; simp)+
qed

lemma nav_targets_ids:
  "state_conforms M \<sigma> \<Longrightarrow> t \<in> set (nav_targets \<sigma> A d ob) \<Longrightarrow> t \<in> set (obj_ids \<sigma>)"
  unfolding nav_targets_def using link_ends_ids(2) by fastforce

lemma rel_ends_nodes:
  assumes REP: "represents \<Sigma> M \<sigma> \<gamma> G" and SC: "state_conforms M \<sigma>"
      and FA: "find_assoc M A = Some ad"
      and R: "\<rho> \<in> set (pg_rels G)" "pg_type G \<rho> = rs_rel_type \<Sigma> A"
  shows "pg_src G \<rho> \<in> set (pg_nodes G) \<and> pg_tgt G \<rho> \<in> set (pg_nodes G)"
proof -
  have "(pg_src G \<rho>, pg_tgt G \<rho>) \<in># rel_pairs G (rs_rel_type \<Sigma> A)"
    using R by (simp add: rel_pairs_def)
  then have "(pg_src G \<rho>, pg_tgt G \<rho>) \<in># link_pairs \<Sigma> \<gamma> \<sigma> A"
    using rep_rel_pairs[OF REP FA] by simp
  then obtain A' l r where LK: "(A', l, r) \<in> set (st_links \<sigma>)"
      and P: "(pg_src G \<rho>, pg_tgt G \<rho>) = orient \<Sigma> A (\<gamma> l, \<gamma> r)"
    by (auto simp: link_pairs_def)
  have "l \<in> set (obj_ids \<sigma>)" "r \<in> set (obj_ids \<sigma>)"
    using link_ends_ids[OF SC LK, of L2R] by simp_all
  then show ?thesis using P rep_nodes[OF REP] by (auto simp: orient_def split: if_splits)
qed

subsection \<open>Matching a one-hop pattern\<close>

lemma concat_map_singleton_if:
  "concat (map (\<lambda>x. if P x then [f x] else []) xs) = map f (filter P xs)"
  by (induction xs) auto

lemma concat_map_none:
  "(\<forall>n\<in>set xs. n \<noteq> a) \<Longrightarrow> concat (map (\<lambda>n. if n = a then F n else []) xs) = []"
  by (induction xs) auto

lemma concat_map_unique:
  "distinct xs \<Longrightarrow> a \<in> set xs \<Longrightarrow> concat (map (\<lambda>n. if n = a then F n else []) xs) = F a"
proof (induction xs)
  case (Cons y ys)
  show ?case
  proof (cases "y = a")
    case True
    then have "\<forall>n\<in>set ys. n \<noteq> a" using Cons.prems by auto
    then show ?thesis using True concat_map_none[of ys a F] by simp
  next
    case False
    then show ?thesis using Cons by simp
  qed
qed simp

lemma matches_hop:
  assumes RS: "r s = Some (CNode n0)" and RT: "r t = None"
      and D: "distinct (pg_nodes G)" and N0: "n0 \<in> set (pg_nodes G)"
      and ENDS: "\<And>\<rho>. \<rho> \<in> set (pg_rels G) \<Longrightarrow> pg_type G \<rho> = T \<Longrightarrow> snd (ends G dir \<rho>) \<in> set (pg_nodes G)"
  shows "matches G r [PPat (NPat (Some s) []) [(RPat None [T] dir, NPat (Some t) [])]] =
         map (\<lambda>\<rho>. r(t \<mapsto> CNode (snd (ends G dir \<rho>))))
             (filter (\<lambda>\<rho>. pg_type G \<rho> = T \<and> fst (ends G dir \<rho>) = n0) (pg_rels G))"
proof -
  let ?hs = "[(RPat None [T] dir, NPat (Some t) [])]"
  let ?P = "\<lambda>\<rho>. pg_type G \<rho> = T \<and> fst (ends G dir \<rho>) = n0"
  have "match_hops G (r, []) n0 ?hs =
        concat (map (\<lambda>\<rho>. if ?P \<rho> then [(r(t \<mapsto> CNode (snd (ends G dir \<rho>))), [\<rho>])] else []) (pg_rels G))"
    apply (simp add: var_ok_def bindo_def RT Let_def)
    apply (intro arg_cong[where f = concat] map_cong refl)
    apply (auto simp: var_ok_def bindo_def RT Let_def dest: ENDS)
    done
  then have HOPS: "match_hops G (r, []) n0 ?hs =
                   map (\<lambda>\<rho>. (r(t \<mapsto> CNode (snd (ends G dir \<rho>))), [\<rho>])) (filter ?P (pg_rels G))"
    by (simp add: concat_map_singleton_if)
  have "match_path G (r, []) (PPat (NPat (Some s) []) ?hs) =
        concat (map (\<lambda>n. if n = n0 then match_hops G (r(s \<mapsto> CNode n), []) n ?hs else []) (pg_nodes G))"
    apply (simp only: match_path.simps)
    apply (intro arg_cong[where f = concat] map_cong refl)
    apply (auto simp: var_ok_def bindo_def RS)
    done
  also have "\<dots> = match_hops G (r(s \<mapsto> CNode n0), []) n0 ?hs"
    by (rule concat_map_unique[OF D N0])
  also have "\<dots> = match_hops G (r, []) n0 ?hs"
    using RS by (simp add: fun_upd_idem)
  finally have PATH: "match_path G (r, []) (PPat (NPat (Some s) []) ?hs) = match_hops G (r, []) n0 ?hs" .
  show ?thesis
    unfolding matches_def using PATH HOPS by (simp add: comp_def)
qed

subsection \<open>The multiset of navigation targets\<close>

definition dswap :: "dir \<Rightarrow> nat \<times> nat \<Rightarrow> nat \<times> nat" where
  "dswap d p = (case d of DOut \<Rightarrow> p | DIn \<Rightarrow> (snd p, fst p))"

lemma ends_dswap: "ends G d \<rho> = dswap d (pg_src G \<rho>, pg_tgt G \<rho>)"
  by (cases d) (simp_all add: dswap_def)

lemma dswap_orient:
  "dswap (nav_dir \<Sigma> A d) ((\<lambda>(A', l, r). orient \<Sigma> A (\<gamma> l, \<gamma> r)) lk) = (\<gamma> (lnear d lk), \<gamma> (lfar d lk))"
  by (cases lk; cases d) (auto simp: dswap_def orient_def nav_dir_def)

lemma mset_hop_list:
  "mset (map (\<lambda>x. snd (f x)) (filter (\<lambda>x. P x \<and> fst (f x) = n) xs)) =
   image_mset snd (filter_mset (\<lambda>p. fst p = n) (image_mset f (filter_mset P (mset xs))))"
  by (induction xs) auto

lemma nav_mset:
  assumes REP: "represents \<Sigma> M \<sigma> \<gamma> G" and SC: "state_conforms M \<sigma>"
      and FA: "find_assoc M A = Some ad" and OB: "ob \<in> set (obj_ids \<sigma>)"
  shows "mset (map (\<lambda>\<rho>. snd (ends G (nav_dir \<Sigma> A d) \<rho>))
                (filter (\<lambda>\<rho>. pg_type G \<rho> = rs_rel_type \<Sigma> A \<and> fst (ends G (nav_dir \<Sigma> A d) \<rho>) = \<gamma> ob)
                        (pg_rels G))) =
         mset (map \<gamma> (nav_targets \<sigma> A d ob))"
proof -
  let ?dir = "nav_dir \<Sigma> A d" and ?T = "rs_rel_type \<Sigma> A"
  let ?LK = "filter_mset (\<lambda>lk. fst lk = A) (mset (st_links \<sigma>))"
  have AM: "A \<in> set (map as_name (m_assocs M))" using find_assoc_Some[OF FA] by force
  have INJ: "inj_on \<gamma> (set (obj_ids \<sigma>))" by (rule rep_inj[OF REP])
  have "image_mset (ends G ?dir) (filter_mset (\<lambda>\<rho>. pg_type G \<rho> = ?T) (mset (pg_rels G))) =
        image_mset (dswap ?dir) (rel_pairs G ?T)"
    by (simp add: rel_pairs_def ends_dswap[abs_def] multiset.map_comp comp_def)
  also have "\<dots> = image_mset (dswap ?dir) (link_pairs \<Sigma> \<gamma> \<sigma> A)"
    using rep_rel_pairs[OF REP FA] by simp
  also have "\<dots> = image_mset (\<lambda>lk. (\<gamma> (lnear d lk), \<gamma> (lfar d lk))) ?LK"
    unfolding link_pairs_def mset_map mset_filter multiset.map_comp
    by (rule image_mset_cong) (simp add: dswap_orient)
  finally have E: "image_mset (ends G ?dir) (filter_mset (\<lambda>\<rho>. pg_type G \<rho> = ?T) (mset (pg_rels G))) =
                   image_mset (\<lambda>lk. (\<gamma> (lnear d lk), \<gamma> (lfar d lk))) ?LK" .
  have FL: "filter_mset (\<lambda>lk. \<gamma> (lnear d lk) = \<gamma> ob) ?LK =
            filter_mset (\<lambda>lk. fst lk = A \<and> lnear d lk = ob) (mset (st_links \<sigma>))"
    unfolding filter_filter_mset
  proof (rule filter_mset_cong[OF refl])
    fix lk assume "lk \<in># mset (st_links \<sigma>)"
    then have "lnear d lk \<in> set (obj_ids \<sigma>)" using link_ends_ids(1)[OF SC] by simp
    then show "(fst lk = A \<and> \<gamma> (lnear d lk) = \<gamma> ob) = (fst lk = A \<and> lnear d lk = ob)"
      using INJ OB by (auto dest: inj_onD)
  qed
  have "mset (map (\<lambda>\<rho>. snd (ends G ?dir \<rho>))
              (filter (\<lambda>\<rho>. pg_type G \<rho> = ?T \<and> fst (ends G ?dir \<rho>) = \<gamma> ob) (pg_rels G))) =
        image_mset snd (filter_mset (\<lambda>p. fst p = \<gamma> ob)
          (image_mset (ends G ?dir) (filter_mset (\<lambda>\<rho>. pg_type G \<rho> = ?T) (mset (pg_rels G)))))"
    by (rule mset_hop_list)
  also have "\<dots> = image_mset snd (filter_mset (\<lambda>p. fst p = \<gamma> ob)
                    (image_mset (\<lambda>lk. (\<gamma> (lnear d lk), \<gamma> (lfar d lk))) ?LK))"
    by (simp only: E)
  also have "\<dots> = image_mset (\<lambda>lk. \<gamma> (lfar d lk)) (filter_mset (\<lambda>lk. \<gamma> (lnear d lk) = \<gamma> ob) ?LK)"
    by (simp only: image_mset_filter_mset_swap[symmetric] multiset.map_comp comp_def fst_conv snd_conv)
  also have "\<dots> = image_mset (\<lambda>lk. \<gamma> (lfar d lk)) (filter_mset (\<lambda>lk. fst lk = A \<and> lnear d lk = ob) (mset (st_links \<sigma>)))"
    by (simp only: FL)
  also have "\<dots> = mset (map \<gamma> (nav_targets \<sigma> A d ob))"
    by (simp add: nav_targets_def multiset.map_comp comp_def)
  finally show ?thesis .
qed

subsection \<open>Evaluation of the navigation rule\<close>

lemma c_comp_true_map:
  "(\<And>z. z \<in> set zs \<Longrightarrow> P (g z) = Some (k z)) \<Longrightarrow>
   c_comp (\<lambda>_. Some (CBool True)) P (map g zs) = Some (map k zs)"
  by (induction zs) auto

lemma nav_pat_eval:
  assumes REP: "represents \<Sigma> M \<sigma> \<gamma> G" and SC: "state_conforms M \<sigma>"
      and FA: "find_assoc M A = Some ad" and OB: "ob \<in> set (obj_ids \<sigma>)" and RT: "r gT = None"
  shows "ceval G (r(gS \<mapsto> CNode (\<gamma> ob))) (EPatComp (nav_pat \<Sigma> A d) None (EVar gT)) =
         (\<lambda>ys. Some (CList ys)) ` perms (mset (map (CNode \<circ> \<gamma>) (nav_targets \<sigma> A d ob)))"
proof -
  let ?r = "r(gS \<mapsto> CNode (\<gamma> ob))" and ?dir = "nav_dir \<Sigma> A d" and ?T = "rs_rel_type \<Sigma> A"
  let ?P = "\<lambda>\<rho>. pg_type G \<rho> = ?T \<and> fst (ends G ?dir \<rho>) = \<gamma> ob"
  let ?ms = "matches G ?r [nav_pat \<Sigma> A d]"
  let ?ys = "map (\<lambda>\<rho>. CNode (snd (ends G ?dir \<rho>))) (filter ?P (pg_rels G))"
  have PB: "pat_comp_ok ?r (nav_pat \<Sigma> A d)"
    using RT by (simp add: pat_comp_ok_def bound_kind_def nav_pat_def opt_set_def)
  have N0: "\<gamma> ob \<in> set (pg_nodes G)" using rep_nodes[OF REP] OB by simp
  have ENDS: "snd (ends G ?dir \<rho>) \<in> set (pg_nodes G)"
    if "\<rho> \<in> set (pg_rels G)" "pg_type G \<rho> = ?T" for \<rho>
    using rel_ends_nodes[OF REP SC FA that] by (cases ?dir) auto
  have MT: "?ms = map (\<lambda>\<rho>. ?r(gT \<mapsto> CNode (snd (ends G ?dir \<rho>)))) (filter ?P (pg_rels G))"
    unfolding nav_pat_def
    by (rule matches_hop) (use RT N0 rep_distinct[OF REP] ENDS in auto)
  have C: "c_comp_o (zip (map (\<lambda>_. Some (CBool True)) ?ms) (map (\<lambda>r'. r' gT) ?ms)) = Some ?ys"
    unfolding c_comp_o_zip MT by (rule c_comp_true_map) simp
  have W: "seqS (map (\<lambda>r'. wdefS (map_option (ceval G r') None)) ?ms) = {map (\<lambda>_. Some (CBool True)) ?ms}"
    by (rule seqS_map_single) simp
  have V: "seqS (map (\<lambda>r'. ceval G r' (EVar gT)) ?ms) = {map (\<lambda>r'. r' gT) ?ms}"
    by (rule seqS_map_single) simp
  have MS: "mset ?ys = mset (map (CNode \<circ> \<gamma>) (nav_targets \<sigma> A d ob))"
    using arg_cong[OF nav_mset[OF REP SC FA OB, of d], of "image_mset CNode"]
    by (simp add: multiset.map_comp comp_def)
  have "ceval G ?r (EPatComp (nav_pat \<Sigma> A d) None (EVar gT)) =
        bindS ((\<lambda>(ws, ps). c_comp_o (zip ws ps)) `
                 ({map (\<lambda>_. Some (CBool True)) ?ms} \<times> {map (\<lambda>r'. r' gT) ?ms}))
              (\<lambda>ys. (\<lambda>ys'. Some (CList ys')) ` perms (mset ys))"
    by (simp only: ceval_in.simps(16) PB if_True W V)
  also have "\<dots> = (\<lambda>ys'. Some (CList ys')) ` perms (mset ?ys)"
    using C by simp
  finally show ?thesis using MS by simp
qed

text \<open>The null guard of \<open>nav_list\<close>.\<close>

lemma case_null_guard_null:
  "allv (ceval G (r(v \<mapsto> CNull)) (ECase [(EIsNull (EVar v), ENullE)] (Some X))) (\<lambda>c. c = CNull)"
  by (rule allv_case) (auto simp: list_all2_Cons2)

lemma case_null_guard:
  assumes "c \<noteq> CNull" and "allv (ceval G (r(v \<mapsto> c)) X) P"
  shows "allv (ceval G (r(v \<mapsto> c)) (ECase [(EIsNull (EVar v), ENullE)] (Some X))) P"
proof (rule allv_case, goal_cases)
  case (1 cs vs dv)
  then have "cs = [Some (CBool False)]" "dv \<in> ceval G (r(v \<mapsto> c)) X"
    using assms(1) by (auto simp: list_all2_Cons2)
  then show ?case using 1 assms(2) by (auto simp: list_all2_Cons2 allv_def)
qed

lemma nav_list_undef:
  assumes EV: "allv (ceval G r E) (\<lambda>c. c = CNull)"
  shows "allv (ceval G r (nav_list \<Sigma> A d E)) (\<lambda>c. c = CNull)"
  unfolding nav_list_def ceval_bind
  by (rule allv_bindS[OF EV]) (simp add: case_null_guard_null)

lemma nav_list_obj:
  assumes REP: "represents \<Sigma> M \<sigma> \<gamma> G" and SC: "state_conforms M \<sigma>"
      and FA: "find_assoc M A = Some ad" and RT: "r gT = None"
      and EV: "allv (ceval G r E) (svrel \<gamma> (set (obj_ids \<sigma>)) (SObjV ob))"
  shows "allv (ceval G r (nav_list \<Sigma> A d E))
           (\<lambda>c. \<exists>ys. c = CList ys \<and> mset ys = mset (map (CNode \<circ> \<gamma>) (nav_targets \<sigma> A d ob)))"
  unfolding nav_list_def ceval_bind
proof (rule allv_bindS[OF EV])
  fix c assume "svrel \<gamma> (set (obj_ids \<sigma>)) (SObjV ob) c"
  then have C: "c = CNode (\<gamma> ob)" and OB: "ob \<in> set (obj_ids \<sigma>)" by simp_all
  show "allv (ceval G (r(gS \<mapsto> c)) (ECase [(EIsNull (EVar gS), ENullE)] (Some (EPatComp (nav_pat \<Sigma> A d) None (EVar gT)))))
          (\<lambda>c. \<exists>ys. c = CList ys \<and> mset ys = mset (map (CNode \<circ> \<gamma>) (nav_targets \<sigma> A d ob)))"
    unfolding C
    by (rule case_null_guard, simp, unfold nav_pat_eval[where r = r, OF REP SC FA OB RT], auto)
qed

text \<open>The to-one guard: a list of exactly one element yields it, anything else \<open>null\<close>.\<close>

lemma to_one_case_list:
  "allv (ceval G (r(gN \<mapsto> CList ys)) (ECase [(EBin XEq (size_of (EVar gN)) (int_lit 1), EFun FHead [EVar gN])] None))
        (\<lambda>c. c = (case ys of [y] \<Rightarrow> y | _ \<Rightarrow> CNull))"
proof (rule allv_case, goal_cases)
  case (1 cs vs dv)
  then have "cs = [Some (CBool (int (length ys) = 1))]" "vs = [c_fun FHead [CList ys]]" "dv = Some CNull"
    by (auto simp: list_all2_Cons2 size_of_def int_lit_def)
  then show ?case by (cases ys rule: remdups_adj.cases) auto
qed

lemma to_one_case_null:
  "allv (ceval G (r(gN \<mapsto> CNull)) (ECase [(EBin XEq (size_of (EVar gN)) (int_lit 1), EFun FHead [EVar gN])] None))
        (\<lambda>c. c = CNull)"
proof (rule allv_case, goal_cases)
  case (1 cs vs dv)
  then have "cs = [Some CNull]" "vs = [Some CNull]" "dv = Some CNull"
    by (auto simp: list_all2_Cons2 size_of_def int_lit_def)
  then show ?case by simp
qed

lemma case_single_list:
  "length ts \<noteq> 1 \<Longrightarrow> (case ts of [t] \<Rightarrow> f t | _ \<Rightarrow> d) = d"
  by (auto split: list.split)

lemma nav_rule:
  assumes REP: "represents \<Sigma> M \<sigma> \<gamma> G" and SC: "state_conforms M \<sigma>"
      and FA: "find_assoc M A = Some ad" and RT: "r gT = None"
      and EV: "allv (ceval G r E) (vrel \<gamma> (set (obj_ids \<sigma>)) v)"
      and TY: "val_ty M \<sigma> v (TS (SClass cl))"
  shows "allv (ceval G r (if upper_le_one (ae_upper (far_end d ad)) then to_one (nav_list \<Sigma> A d E)
                          else nav_list \<Sigma> A d E))
              (vrel \<gamma> (set (obj_ids \<sigma>)) (case v of VS (SObjV ob) \<Rightarrow> nav_value M \<sigma> A d ob | _ \<Rightarrow> Undef))"
proof -
  let ?Ob = "set (obj_ids \<sigma>)"
  obtain x where V: "v = VS x" and X: "x = SUndef \<or> (\<exists>ob. x = SObjV ob)"
    using TY by (cases v; cases "case v of VS x \<Rightarrow> x") auto
  have EX: "allv (ceval G r E) (svrel \<gamma> ?Ob x)" using EV V by (simp add: allv_def)
  show ?thesis
  proof (cases "x = SUndef")
    case True
    have NL: "allv (ceval G r (nav_list \<Sigma> A d E)) (\<lambda>c. c = CNull)"
      by (rule nav_list_undef, rule allv_mono[OF EX]) (simp add: True)
    show ?thesis
    proof (cases "upper_le_one (ae_upper (far_end d ad))")
      case U: True
      have "allv (ceval G r (to_one (nav_list \<Sigma> A d E))) (\<lambda>c. c = CNull)"
        unfolding to_one_def ceval_bind by (rule allv_bindS[OF NL]) (hypsubst, rule to_one_case_null)
      then show ?thesis using U V True by (simp add: allv_def)
    next
      case False
      then show ?thesis using NL V True by (simp add: allv_def)
    qed
  next
    case False
    then obtain ob where XO: "x = SObjV ob" using X by blast
    let ?ts = "nav_targets \<sigma> A d ob"
    have NL: "allv (ceval G r (nav_list \<Sigma> A d E))
                (\<lambda>c. \<exists>ys. c = CList ys \<and> mset ys = mset (map (CNode \<circ> \<gamma>) ?ts))"
      by (rule nav_list_obj[where r = r, OF REP SC FA RT]) (use EX XO in simp)
    have TS: "\<forall>t\<in>set ?ts. t \<in> ?Ob" using nav_targets_ids[OF SC] by blast
    show ?thesis
    proof (cases "upper_le_one (ae_upper (far_end d ad))")
      case U: True
      have "allv (ceval G r (to_one (nav_list \<Sigma> A d E))) (vrel \<gamma> ?Ob (nav_value M \<sigma> A d ob))"
        unfolding to_one_def ceval_bind
      proof (rule allv_bindS[OF NL])
        fix l assume "\<exists>ys. l = CList ys \<and> mset ys = mset (map (CNode \<circ> \<gamma>) ?ts)"
        then obtain ys where L: "l = CList ys" and YS: "mset ys = mset (map (CNode \<circ> \<gamma>) ?ts)" by blast
        have LEN: "length ys = length ?ts" using arg_cong[OF YS, of size] by simp
        have VR: "vrel \<gamma> ?Ob (nav_value M \<sigma> A d ob) (case ys of [y] \<Rightarrow> y | _ \<Rightarrow> CNull)"
        proof (cases "length ?ts = 1")
          case L1: True
          then obtain t where T: "?ts = [t]" by (cases ?ts rule: list.exhaust; cases "tl ?ts") auto
          then have "ys = [CNode (\<gamma> t)]" using YS by simp
          then show ?thesis using U T TS FA by (simp add: nav_value_def Let_def)
        next
          case L1: False
          then have "(case ys of [y] \<Rightarrow> y | _ \<Rightarrow> CNull) = CNull" using LEN by (auto split: list.split)
          then show ?thesis using U FA L1 by (auto simp: nav_value_def Let_def split: list.split)
        qed
        show "allv (ceval G (r(gN \<mapsto> l)) (ECase [(EBin XEq (size_of (EVar gN)) (int_lit 1),
                                                     EFun FHead [EVar gN])] None))
                        (vrel \<gamma> ?Ob (nav_value M \<sigma> A d ob))"
          unfolding L by (rule allv_mono[OF to_one_case_list]) (use VR in simp)
      qed
      then show ?thesis using U V XO by simp
    next
      case NU: False
      have "list_all2 (svrel \<gamma> ?Ob) (map SObjV ?ts) (map (CNode \<circ> \<gamma>) ?ts)"
        using TS by (simp add: list_all2_conv_all_nth)
      then have MR: "mrel \<gamma> ?Ob (mset (map SObjV ?ts)) (map (CNode \<circ> \<gamma>) ?ts)"
        unfolding mrel_def by blast
      have "allv (ceval G r (nav_list \<Sigma> A d E)) (vrel \<gamma> ?Ob (nav_value M \<sigma> A d ob))"
        by (rule allv_mono[OF NL]) (use NU FA mrel_perm[OF MR] in \<open>auto simp: nav_value_def Let_def\<close>)
      then show ?thesis using NU V XO by simp
    qed
  qed
qed

subsection \<open>Attribute access\<close>

lemma pval_rel: "svrel \<gamma> Ob (sval_of_pval p) (gval_c (gval_of_pval p))"
  by (cases p) auto

lemma attr_rule:
  assumes REP: "represents \<Sigma> M \<sigma> \<gamma> G"
      and FA: "find_attr M ak = Some dd" and SUB: "subclass_of M cl (ad_owner dd)"
      and EV: "allv (ceval G r E) (vrel \<gamma> (set (obj_ids \<sigma>)) v)"
      and TY: "val_ty M \<sigma> v (TS (SClass cl))"
  shows "allv (ceval G r (EProp E (rs_attr_key \<Sigma> ak)))
              (vrel \<gamma> (set (obj_ids \<sigma>))
                (case v of
                   VS (SObjV ob) \<Rightarrow> (case st_slots \<sigma> ob ak of Some p \<Rightarrow> VS (sval_of_pval p) | None \<Rightarrow> Undef)
                 | _ \<Rightarrow> Undef))"
proof -
  obtain x where V: "v = VS x" and X: "x = SUndef \<or> (\<exists>ob. x = SObjV ob \<and> is_instance M \<sigma> ob cl)"
    using TY by (cases v; cases "case v of VS x \<Rightarrow> x") auto
  show ?thesis
    unfolding ceval_in.simps(3) dchk_exact
  proof (rule allv_image[OF EV])
    fix c assume R: "vrel \<gamma> (set (obj_ids \<sigma>)) v c"
    from X show "\<exists>y. Option.bind (Some c) (\<lambda>v. c_prop G v (rs_attr_key \<Sigma> ak)) = Some y \<and>
                    vrel \<gamma> (set (obj_ids \<sigma>))
                      (case v of
                         VS (SObjV ob) \<Rightarrow> (case st_slots \<sigma> ob ak of Some p \<Rightarrow> VS (sval_of_pval p) | None \<Rightarrow> Undef)
                       | _ \<Rightarrow> Undef) y"
    proof (elim disjE exE conjE)
      assume "x = SUndef"
      then show ?thesis using V R by simp
    next
      fix ob assume XO: "x = SObjV ob" and INST: "is_instance M \<sigma> ob cl"
      obtain c0 where C0: "class_of \<sigma> ob = Some c0" "subclass_of M c0 cl"
        using INST by (auto simp: is_instance_def)
      have IN: "(ob, c0) \<in> set (st_objects \<sigma>)" using class_of_Some_in[OF C0(1)] .
      have APP: "applicable M c0 dd"
        using find_attr_Some[OF FA] C0(2) SUB by (auto simp: applicable_def intro: subclass_trans)
      have AK: "attr_ref dd = ak" using find_attr_Some[OF FA] by simp
      have P: "pg_nprops G (\<gamma> ob) (rs_attr_key \<Sigma> ak) = map_option gval_of_pval (st_slots \<sigma> ob ak)"
        using REP IN APP AK unfolding represents_def by fastforce
      have "c = CNode (\<gamma> ob)" using R V XO by simp
      then show ?thesis
        using V XO P pval_rel by (auto simp: prop_c_def split: option.splits)
    qed
  qed
qed

end
