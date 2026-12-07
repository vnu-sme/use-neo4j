theory TaggedGraph
  imports TaggedOperators
begin

section \<open>Graphs read by the tagged queries\<close>

definition temp_name :: "vname \<Rightarrow> bool" where
  "temp_name y \<longleftrightarrow> take 1 y = ''_''"

lemma temp_name_distinct: "temp_name y \<Longrightarrow> y \<noteq> ''self'' \<and> (\<forall>x. vn x \<noteq> y)"
  by (auto simp: temp_name_def vn_def)

lemma vn_inj[simp]: "vn x = vn y \<longleftrightarrow> x = y"
  by (simp add: vn_def)

lemma vn_not_self[simp]: "vn x \<noteq> ''self''" "''self'' \<noteq> vn x"
  by (simp_all add: vn_def)

locale tagged_graph =
  fixes \<Sigma> :: rep_spec and M :: ocl_model and G :: "(oid, 'e) property_graph"
    and \<omega> :: "cy_val multiset \<Rightarrow> cy_val list"
  assumes omega: "\<And>m. mset (\<omega> m) = m"
    and fin_nodes: "finite (pg_nodes G)"
    and fin_edges: "finite (pg_edges G)"
    and src_node: "\<And>e. e \<in> pg_edges G \<Longrightarrow> pg_source G e \<in> pg_nodes G"
    and tgt_node: "\<And>e. e \<in> pg_edges G \<Longrightarrow> pg_target G e \<in> pg_nodes G"
    and id_prop: "\<And>n. n \<in> pg_nodes G \<Longrightarrow> pg_node_properties G n (sigma_id_key \<Sigma>) = Some (PGVString n)"
    and outside: "\<And>n k. n \<notin> pg_nodes G \<Longrightarrow> pg_node_properties G n k = None"
    and attr_typed:
      "\<And>c a i q. attribute_resolves M c a \<Longrightarrow>
         ocl_type_of_model_type (attr_type (resolved_attribute M c a)) \<in> {OTBool, OTInt, OTReal, OTString} \<Longrightarrow>
         pg_node_properties G i (sigma_attr_key \<Sigma> (attr_key_of (resolved_attribute M c a))) = Some q \<Longrightarrow>
         spay (ocl_type_of_model_type (attr_type (resolved_attribute M c a))) (pg_value_sem q) =
           Some (cy_of_pg q)"
begin

definition oA :: "oid \<Rightarrow> cname \<times> aname \<Rightarrow> sem_value" where
  "oA i ak = graph_attr_observation G i (sigma_attr_key \<Sigma> ak)"

definition oN :: "oid \<Rightarrow> nav_ref \<Rightarrow> collection_kind \<Rightarrow> sem_value list" where
  "oN i n k = graph_nav_observation G i (lower_nav \<Sigma> n k)"

definition oX :: "cname \<Rightarrow> sem_value list" where
  "oX c = graph_scan_observation G (sigma_class_label \<Sigma> c)"

definition env_ok :: "type_env \<Rightarrow> sem_env \<Rightarrow> cy_env \<Rightarrow> oid \<Rightarrow> bool" where
  "env_ok \<Gamma> \<rho> \<sigma> s \<longleftrightarrow>
     s \<in> pg_nodes G \<and> map_of \<sigma> ''self'' = Some (CVNode s) \<and>
     (\<forall>x t. env_lookup \<Gamma> x = Some t \<longrightarrow>
        (\<exists>c. map_of \<sigma> (vn x) = Some c \<and> Rv t (sem_lookup \<rho> x) c))"

lemma env_ok_temp:
  assumes "env_ok \<Gamma> \<rho> \<sigma> s" "temp_name y"
  shows "env_ok \<Gamma> \<rho> ((y, c) # \<sigma>) s"
  using assms temp_name_distinct[OF assms(2)] unfolding env_ok_def by (auto simp del: vn_inj)

lemma env_ok_bind:
  assumes "env_ok \<Gamma> \<rho> \<sigma> s" "Rv t v c"
  shows "env_ok ((x, t) # \<Gamma>) ((x, v) # \<rho>) ((vn x, c) # \<sigma>) s"
  using assms unfolding env_ok_def by auto

lemma temp_names[simp]:
  "temp_name ''_u''" "temp_name ''_l''" "temp_name ''_r''" "temp_name ''_k''" "temp_name ''_ic''"
  "temp_name ''_as''" "temp_name ''_slots''" "temp_name ''_slot''" "temp_name ''_ns''"
  "temp_name ''_nm''" "temp_name ''_mp''" "temp_name ''_cs''" "temp_name ''_fp''"
  "temp_name ''_rows''" "temp_name ''_fold''" "temp_name ''_fi''" "temp_name ''_preds''"
  by (simp_all add: temp_name_def)

lemma eval_self:
  assumes "env_ok \<Gamma> \<rho> \<sigma> s"
  shows "cx_eval \<omega> G \<sigma> (tagObj \<Sigma> C ''self'') = Some (valS (OTObject C) (CVStr s))"
  using assms id_prop by (simp add: env_ok_def tagObj_def)


subsection \<open>Row enumeration\<close>

lemma omega_empty[simp]: "\<omega> {#} = []"
  using omega[of "{#}"] by simp

lemma omega_single[simp]: "\<omega> {#x#} = [x]"
proof -
  have M: "mset (\<omega> {#x#}) = {#x#}" by (rule omega)
  show ?thesis
  proof (cases "\<omega> {#x#}")
    case Nil then show ?thesis using M by simp
  next
    case (Cons y ys)
    then have "add_mset y (mset ys) = {#x#}" using M by simp
    then show ?thesis using Cons by (auto simp: add_mset_eq_single)
  qed
qed

lemma omega_length: "length (\<omega> m) = size m"
  by (metis omega size_mset)

lemma cy_rows_some:
  "cy_rows \<omega> d (image_mset (\<lambda>x. Some (f x)) N) =
   Some (CVList (\<omega> (if d then mset_set (f ` set_mset N) else image_mset f N)))"
  by (auto simp: cy_rows_def image_mset.compositionality o_def image_image)


subsection \<open>Matching a node by its identifier\<close>

lemma node_has_id:
  "node_has G n (sigma_id_key \<Sigma>) (CVStr i) \<longleftrightarrow> n \<in> pg_nodes G \<and> n = i"
  using id_prop by (auto simp: node_has_def)

lemma node_has_null: "\<not> node_has G n k CVNull"
  by (simp add: node_has_def)

lemma id_match_set:
  "{n. node_has G n (sigma_id_key \<Sigma>) (CVStr i)} = (if i \<in> pg_nodes G then {i} else {})"
  by (auto simp: node_has_id)

lemma null_match_set: "{n. node_has G n k CVNull} = {}"
  by (simp add: node_has_null)

lemma nav_dir_cases:
  "nav_dir \<Sigma> n = CyOut \<and> qn_traversal (lower_nav \<Sigma> n k) = TraverseOut \<or>
   nav_dir \<Sigma> n = CyIn \<and> qn_traversal (lower_nav \<Sigma> n k) = TraverseIn"
  by (cases "physical_traversal (sigma_assoc_direction \<Sigma> (nav_assoc_key n)) (nav_direction n)")
     (simp_all add: nav_dir_def lower_nav_def)

lemma hop_edges_id:
  "hop_edges G (sigma_id_key \<Sigma>) (CVStr i) (sigma_assoc_type \<Sigma> (nav_assoc_key n)) (nav_dir \<Sigma> n) =
   graph_nav_edges G i (lower_nav \<Sigma> n k)"
  using nav_dir_cases[of n k]
  by (auto simp: hop_edges_def graph_nav_edges_def node_has_id lower_nav_def src_node tgt_node)

lemma hop_edges_null: "hop_edges G k CVNull t d = {}"
  by (simp add: hop_edges_def node_has_null)

lemma nav_edges_finite: "finite (graph_nav_edges G i q)"
  using fin_edges by (cases "qn_traversal q") (simp_all add: graph_nav_edges_def)

lemma hop_far_endpoint:
  "e \<in> graph_nav_edges G i (lower_nav \<Sigma> n k) \<Longrightarrow>
   hop_far G (nav_dir \<Sigma> n) e = graph_nav_endpoint G (lower_nav \<Sigma> n k) e"
  using nav_dir_cases[of n k] by (auto simp: graph_nav_endpoint_def)

lemma far_node:
  "e \<in> graph_nav_edges G i q \<Longrightarrow> hop_far G d e \<in> pg_nodes G"
  by (cases d; cases "qn_traversal q") (auto simp: graph_nav_edges_def src_node tgt_node)

lemma nav_ids_endpoints:
  "graph_nav_ids G i q = graph_nav_endpoint G q ` graph_nav_edges G i q"
  by (cases "qn_traversal q") (auto simp: graph_nav_ids_def graph_nav_edges_def graph_nav_endpoint_def)

lemma nav_ids_finite: "finite (graph_nav_ids G i q)"
  using nav_ids_endpoints nav_edges_finite by simp

lemma scan_finite: "finite (graph_scan_ids G l)"
  using fin_nodes by (simp add: graph_scan_ids_def)


lemma Rv_obj: "Rv (OTObject c) v x \<Longrightarrow>
  (v = SUndefined \<and> x = valBotS (OTObject c)) \<or> (\<exists>i. v = SObject i \<and> x = valS (OTObject c) (CVStr i))"
  by (cases v) auto

lemma cy_of_pg_not_null: "cy_of_pg q \<noteq> CVNull"
  by (cases q) simp_all


subsection \<open>Attribute access\<close>

definition attr_plan :: "cx_expr \<Rightarrow> ocl_type \<Rightarrow> property_key \<Rightarrow> cx_expr" where
  "attr_plan ee T k =
     bind ''_as'' ee
       (bind ''_slots''
          (XCollectKey ''_o'' (sigma_id_key \<Sigma>) (pay (XVar ''_as'')) (XProp (XVar ''_o'') k))
          (bind ''_slot'' (XFun FHead (XVar ''_slots''))
             (XCase [(isB (XVar ''_as''), botX T),
                     (XBin XAnd (XBin XEq (XFun FSize (XVar ''_slots'')) (XInt 1))
                                (XNot (XIsNull (XVar ''_slot''))),
                      tagS T (XVar ''_slot''))]
                (botX T))))"

lemma attr_correct:
  assumes E: "cx_eval \<omega> G \<sigma> ee = Some ce" and RE: "Rv (OTObject c) ve ce"
      and AR: "attribute_resolves M c a"
      and PT: "ocl_type_of_model_type (attr_type (resolved_attribute M c a)) \<in> {OTBool, OTInt, OTReal, OTString}"
  shows "\<exists>c'. cx_eval \<omega> G \<sigma>
               (attr_plan ee (ocl_type_of_model_type (attr_type (resolved_attribute M c a)))
                  (sigma_attr_key \<Sigma> (attr_key_of (resolved_attribute M c a)))) = Some c' \<and>
             Rv (ocl_type_of_model_type (attr_type (resolved_attribute M c a)))
                (case ve of SObject i \<Rightarrow> oA i (attr_key_of (resolved_attribute M c a)) | _ \<Rightarrow> SUndefined) c'"
proof -
  let ?T = "ocl_type_of_model_type (attr_type (resolved_attribute M c a))"
  let ?k = "sigma_attr_key \<Sigma> (attr_key_of (resolved_attribute M c a))"
  have SC: "\<not> is_collection_type ?T" using PT by auto
  from Rv_obj[OF RE] show ?thesis
  proof (elim disjE exE conjE)
    assume V: "ve = SUndefined" "ce = valBotS (OTObject c)"
    then show ?thesis using E SC
      by (simp add: attr_plan_def pay_def isB_def null_match_set cy_rows_def valBotS_def cy_and_def)
  next
    fix i assume V: "ve = SObject i" "ce = valS (OTObject c) (CVStr i)"
    have OA: "oA i (attr_key_of (resolved_attribute M c a)) = pg_option_sem (pg_node_properties G i ?k)"
      by (simp add: oA_def graph_attr_observation_def)
    show ?thesis
    proof (cases "i \<in> pg_nodes G")
      case False
      then show ?thesis using E SC V OA outside[OF False]
        by (simp add: attr_plan_def pay_def isB_def id_match_set cy_rows_def valS_def cy_and_def)
    next
      case True
      show ?thesis
      proof (cases "pg_node_properties G i ?k")
        case None
        then show ?thesis using E SC V OA True
          by (simp add: attr_plan_def pay_def isB_def id_match_set cy_rows_def valS_def cy_and_def)
      next
        case (Some q)
        have SP: "spay ?T (pg_value_sem q) = Some (cy_of_pg q)" using attr_typed[OF AR PT Some] .
        then show ?thesis using E SC V OA True Some cy_of_pg_not_null[of q] Rv_valS[OF SP SC]
          by (simp add: attr_plan_def pay_def isB_def id_match_set cy_rows_def valS_def cy_and_def)
      qed
    qed
  qed
qed



subsection \<open>Navigation\<close>

lemma eval_hop_id:
  assumes KE: "cx_eval \<omega> G \<sigma> ke = Some (CVStr i)"
      and RR: "\<And>j m. j \<in> pg_nodes G \<Longrightarrow>
                 cx_eval \<omega> G ((''_t'', CVNode j) # (''_o'', m) # \<sigma>) r = Some (f j)"
  shows "cx_eval \<omega> G \<sigma>
           (XCollectHop ''_o'' (sigma_id_key \<Sigma>) ke (sigma_assoc_type \<Sigma> (nav_assoc_key n))
              (nav_dir \<Sigma> n) ''_t'' dist r) =
         Some (CVList (\<omega> (if dist then mset_set (f ` graph_nav_ids G i (lower_nav \<Sigma> n k))
                          else image_mset (\<lambda>e. f (graph_nav_endpoint G (lower_nav \<Sigma> n k) e))
                                 (mset_set (graph_nav_edges G i (lower_nav \<Sigma> n k))))))"
proof -
  let ?q = "lower_nav \<Sigma> n k"
  let ?E = "graph_nav_edges G i ?q"
  have FE: "finite ?E" by (rule nav_edges_finite)
  have IM: "image_mset (\<lambda>ed. cx_eval \<omega> G ((''_t'', CVNode (hop_far G (nav_dir \<Sigma> n) ed)) #
                                (''_o'', CVNode (hop_near G (nav_dir \<Sigma> n) ed)) # \<sigma>) r) (mset_set ?E) =
            image_mset (\<lambda>ed. Some (f (graph_nav_endpoint G ?q ed))) (mset_set ?E)"
  proof (rule image_mset_cong)
    fix ed assume "ed \<in># mset_set ?E"
    then have ED: "ed \<in> ?E" using FE by simp
    have J: "hop_far G (nav_dir \<Sigma> n) ed \<in> pg_nodes G" by (rule far_node[OF ED])
    have "cx_eval \<omega> G ((''_t'', CVNode (hop_far G (nav_dir \<Sigma> n) ed)) #
            (''_o'', CVNode (hop_near G (nav_dir \<Sigma> n) ed)) # \<sigma>) r =
          Some (f (hop_far G (nav_dir \<Sigma> n) ed))" by (rule RR[OF J])
    then show "cx_eval \<omega> G ((''_t'', CVNode (hop_far G (nav_dir \<Sigma> n) ed)) #
            (''_o'', CVNode (hop_near G (nav_dir \<Sigma> n) ed)) # \<sigma>) r =
          Some (f (graph_nav_endpoint G ?q ed))"
      using hop_far_endpoint[OF ED] by simp
  qed
  have IMG: "(\<lambda>ed. f (graph_nav_endpoint G ?q ed)) ` ?E = f ` graph_nav_ids G i ?q"
    by (simp add: nav_ids_endpoints image_image)
  show ?thesis
    using KE IM IMG FE
    by (simp add: hop_edges_id[of i n k] cy_rows_some)
qed

lemma ids_as_values_single:
  assumes "finite A" "card A = 1"
  shows "\<exists>j. A = {j} \<and> ids_as_values A = [SObject j]"
proof -
  obtain j where A: "A = {j}" using assms(2) card_1_singletonE by blast
  have "length (ids_as_values A) = 1" using ids_as_values_card[OF assms(1)] assms(2) by simp
  moreover have "set (ids_as_values A) = {SObject j}" using ids_as_values_set[OF assms(1)] A by simp
  ultimately have "ids_as_values A = [SObject j]"
    by (cases "ids_as_values A") (auto simp: length_Suc_conv)
  then show ?thesis using A by blast
qed

lemma card_CVStr: "card (CVStr ` A) = card A"
  by (rule card_image) (simp add: inj_on_def)

definition nav_one_plan :: "cx_expr \<Rightarrow> nav_ref \<Rightarrow> cname \<Rightarrow> cx_expr" where
  "nav_one_plan ee n D =
     bind ''_ns'' ee
       (bind ''_nm''
          (XCollectHop ''_o'' (sigma_id_key \<Sigma>) (pay (XVar ''_ns'')) (sigma_assoc_type \<Sigma> (nav_assoc_key n))
             (nav_dir \<Sigma> n) ''_t'' True (XProp (XVar ''_t'') (sigma_id_key \<Sigma>)))
          (XCase [(isB (XVar ''_ns''), botX (OTObject D)),
                  (XBin XEq (XFun FSize (XVar ''_nm'')) (XInt 1),
                   tagS (OTObject D) (XFun FHead (XVar ''_nm'')))]
             (botX (OTObject D))))"

lemma nav_one_correct:
  assumes E: "cx_eval \<omega> G \<sigma> ee = Some ce" and RE: "Rv (OTObject c) ve ce"
  shows "\<exists>c'. cx_eval \<omega> G \<sigma> (nav_one_plan ee n D) = Some c' \<and>
             Rv (OTObject D)
                (case ve of SObject i \<Rightarrow> (case oN i n CKSet of [v] \<Rightarrow> v | _ \<Rightarrow> SUndefined)
                          | _ \<Rightarrow> SUndefined) c'"
  using Rv_obj[OF RE]
proof (elim disjE exE conjE)
  assume V: "ve = SUndefined" "ce = valBotS (OTObject c)"
  have "cx_eval \<omega> G ((''_ns'', ce) # \<sigma>) (pay (XVar ''_ns'')) = Some CVNull"
    using V by (simp add: pay_def valBotS_def)
  then show ?thesis using E V
    by (simp add: nav_one_plan_def isB_def valBotS_def pay_def hop_edges_null cy_rows_def)
next
  fix i assume V: "ve = SObject i" "ce = valS (OTObject c) (CVStr i)"
  let ?q = "lower_nav \<Sigma> n CKSet"
  let ?A = "graph_nav_ids G i ?q"
  have FA: "finite ?A" by (rule nav_ids_finite)
  have KE: "cx_eval \<omega> G ((''_ns'', ce) # \<sigma>) (pay (XVar ''_ns'')) = Some (CVStr i)"
    using V by (simp add: pay_def valS_def)
  have HOP: "cx_eval \<omega> G ((''_ns'', ce) # \<sigma>)
               (XCollectHop ''_o'' (sigma_id_key \<Sigma>) (pay (XVar ''_ns'')) (sigma_assoc_type \<Sigma> (nav_assoc_key n))
                  (nav_dir \<Sigma> n) ''_t'' True (XProp (XVar ''_t'') (sigma_id_key \<Sigma>))) =
             Some (CVList (\<omega> (mset_set (CVStr ` ?A))))"
    using eval_hop_id[OF KE, of "XProp (XVar ''_t'') (sigma_id_key \<Sigma>)" CVStr n True CKSet] id_prop
    by simp
  have OBS: "oN i n CKSet = ids_as_values ?A"
    by (simp add: oN_def graph_nav_observation_def lower_nav_def)
  have LEN: "length (\<omega> (mset_set (CVStr ` ?A))) = card ?A"
    using FA by (simp add: omega_length card_CVStr)
  show ?thesis
  proof (cases "card ?A = 1")
    case True
    then obtain j where A: "?A = {j}" "ids_as_values ?A = [SObject j]"
      using ids_as_values_single[OF FA] by blast
    then show ?thesis using E V HOP OBS
      by (simp add: nav_one_plan_def isB_def valS_def)
  next
    case False
    have "length (ids_as_values ?A) \<noteq> 1" using False ids_as_values_card[OF FA] by simp
    then have "(case ids_as_values ?A of [v] \<Rightarrow> v | _ \<Rightarrow> SUndefined) = SUndefined"
      by (cases "ids_as_values ?A" rule: list.exhaust; cases "tl (ids_as_values ?A)") auto
    then show ?thesis using E V HOP OBS LEN False
      by (simp add: nav_one_plan_def isB_def valS_def valBotS_def)
  qed
qed


lemma eval_materialize:
  assumes "cx_eval \<omega> G \<sigma> e = Some (CVMap [(kItems, CVList ys), (kBot, CVBool b)])"
      and "is_collection_type T"
  shows "cx_eval \<omega> G \<sigma> (materialize T e) = Some (if b then valC T [] True else valC T ys False)"
  using assms by (simp add: materialize_def itemsX_def valC_def tagC_def botX_def)

lemma eval_tagObj:
  "map_of \<sigma> v = Some (CVNode j) \<Longrightarrow> j \<in> pg_nodes G \<Longrightarrow>
   cx_eval \<omega> G \<sigma> (tagObj \<Sigma> D v) = Some (valS (OTObject D) (CVStr j))"
  using id_prop by (simp add: tagObj_def valS_def)

lemma Rv_obj_set:
  assumes "finite A"
      and "mset ys = mset_set ((\<lambda>j. valS (OTObject D) (CVStr j)) ` A)"
  shows "Rv (OTSet (OTObject D)) (SCollection (ids_as_values A)) (valC (OTSet (OTObject D)) ys False)"
proof -
  let ?xs = "ids_as_values A"
  let ?g = "\<lambda>v. case v of SObject j \<Rightarrow> valS (OTObject D) (CVStr j) | _ \<Rightarrow> CVNull"
  have D: "distinct ?xs" using ids_as_values_distinct[OF assms(1)] .
  have S: "set ?xs = SObject ` A" using ids_as_values_set[OF assms(1)] .
  have INJ: "inj_on ?g (SObject ` A)" by (auto simp: inj_on_def valS_def)
  have "image_mset ?g (mset ?xs) = image_mset ?g (mset_set (SObject ` A))"
    using mset_set_set[OF D] S by simp
  also have "\<dots> = mset_set (?g ` SObject ` A)" using image_mset_mset_set[OF INJ] .
  also have "?g ` SObject ` A = (\<lambda>j. valS (OTObject D) (CVStr j)) ` A" by (auto simp: image_image)
  finally have M: "mset ys = image_mset ?g (mset ?xs)" using assms(2) by simp
  have "Rl (OTObject D) ?xs ys" by (rule Rl_of_image[OF M]) (use S in auto)
  then show ?thesis using D by auto
qed

lemma Rv_obj_bag:
  assumes "mset ys = image_mset (\<lambda>e. valS (OTObject D) (CVStr (h e))) (mset_set E)" "finite E"
  shows "Rv (OTBag (OTObject D)) (SCollection (map (\<lambda>e. SObject (h e)) (link_enumeration E)))
            (valC (OTBag (OTObject D)) ys False)"
proof -
  let ?xs = "map (\<lambda>e. SObject (h e)) (link_enumeration E)"
  let ?g = "\<lambda>v. case v of SObject j \<Rightarrow> valS (OTObject D) (CVStr j) | _ \<Rightarrow> CVNull"
  have LE: "mset (link_enumeration E) = mset_set E"
    using link_enumeration_correct[OF assms(2)] mset_set_set by metis
  have M: "mset ys = image_mset ?g (mset ?xs)"
    using assms(1) LE by (simp add: image_mset.compositionality o_def)
  have "Rl (OTObject D) ?xs ys" by (rule Rl_of_image[OF M]) auto
  then show ?thesis by auto
qed

definition nav_many_plan :: "cx_expr \<Rightarrow> nav_ref \<Rightarrow> cname \<Rightarrow> ocl_type \<Rightarrow> bool \<Rightarrow> cx_expr" where
  "nav_many_plan ee n D T uq =
     materialize T
       (bind ''_ns'' ee
          (XMap [(kItems,
                  XCollectHop ''_o'' (sigma_id_key \<Sigma>) (pay (XVar ''_ns''))
                    (sigma_assoc_type \<Sigma> (nav_assoc_key n)) (nav_dir \<Sigma> n) ''_t'' uq (tagObj \<Sigma> D ''_t'')),
                 (kBot, XBin XOr (isB (XVar ''_ns'')) (XBool False))]))"

lemma nav_many_correct:
  assumes E: "cx_eval \<omega> G \<sigma> ee = Some ce" and RE: "Rv (OTObject c) ve ce"
      and T: "T = (if uq then OTSet (OTObject D) else OTBag (OTObject D))"
  shows "\<exists>c'. cx_eval \<omega> G \<sigma> (nav_many_plan ee n D T uq) = Some c' \<and>
             Rv T (case ve of SObject i \<Rightarrow> SCollection (oN i n (if uq then CKSet else CKBag))
                          | _ \<Rightarrow> SUndefined) c'"
proof -
  have CT: "is_collection_type T" using T by simp
  from Rv_obj[OF RE] show ?thesis
  proof (elim disjE exE conjE)
    assume V: "ve = SUndefined" "ce = valBotS (OTObject c)"
    have "cx_eval \<omega> G \<sigma> (bind ''_ns'' ee
          (XMap [(kItems,
                  XCollectHop ''_o'' (sigma_id_key \<Sigma>) (pay (XVar ''_ns''))
                    (sigma_assoc_type \<Sigma> (nav_assoc_key n)) (nav_dir \<Sigma> n) ''_t'' uq (tagObj \<Sigma> D ''_t'')),
                 (kBot, XBin XOr (isB (XVar ''_ns'')) (XBool False))])) =
          Some (CVMap [(kItems, CVList []), (kBot, CVBool True)])"
      using E V by (simp add: pay_def isB_def valBotS_def hop_edges_null cy_rows_def cy_or_def)
    then show ?thesis using V CT by (simp add: nav_many_plan_def eval_materialize)
  next
    fix i assume V: "ve = SObject i" "ce = valS (OTObject c) (CVStr i)"
    let ?k = "if uq then CKSet else CKBag"
    let ?q = "lower_nav \<Sigma> n ?k"
    let ?f = "\<lambda>j. valS (OTObject D) (CVStr j)"
    have KE: "cx_eval \<omega> G ((''_ns'', ce) # \<sigma>) (pay (XVar ''_ns'')) = Some (CVStr i)"
      using V by (simp add: pay_def valS_def)
    have RR: "\<And>j m. j \<in> pg_nodes G \<Longrightarrow>
                cx_eval \<omega> G ((''_t'', CVNode j) # (''_o'', m) # (''_ns'', ce) # \<sigma>) (tagObj \<Sigma> D ''_t'') =
                Some (?f j)"
      by (rule eval_tagObj) simp_all
    have HOP: "cx_eval \<omega> G ((''_ns'', ce) # \<sigma>)
                 (XCollectHop ''_o'' (sigma_id_key \<Sigma>) (pay (XVar ''_ns''))
                    (sigma_assoc_type \<Sigma> (nav_assoc_key n)) (nav_dir \<Sigma> n) ''_t'' uq (tagObj \<Sigma> D ''_t'')) =
               Some (CVList (\<omega> (if uq then mset_set (?f ` graph_nav_ids G i ?q)
                               else image_mset (\<lambda>e. ?f (graph_nav_endpoint G ?q e))
                                      (mset_set (graph_nav_edges G i ?q)))))"
      by (rule eval_hop_id[OF KE RR])
    let ?ys = "\<omega> (if uq then mset_set (?f ` graph_nav_ids G i ?q)
                  else image_mset (\<lambda>e. ?f (graph_nav_endpoint G ?q e)) (mset_set (graph_nav_edges G i ?q)))"
    have INNER: "cx_eval \<omega> G \<sigma> (bind ''_ns'' ee
          (XMap [(kItems,
                  XCollectHop ''_o'' (sigma_id_key \<Sigma>) (pay (XVar ''_ns''))
                    (sigma_assoc_type \<Sigma> (nav_assoc_key n)) (nav_dir \<Sigma> n) ''_t'' uq (tagObj \<Sigma> D ''_t'')),
                 (kBot, XBin XOr (isB (XVar ''_ns'')) (XBool False))])) =
          Some (CVMap [(kItems, CVList ?ys), (kBot, CVBool False)])"
      using HOP E V by (simp add: isB_def valS_def cy_or_def)
    have MAT: "cx_eval \<omega> G \<sigma> (nav_many_plan ee n D T uq) = Some (valC T ?ys False)"
      unfolding nav_many_plan_def using eval_materialize[OF INNER CT] by simp
    have "Rv T (SCollection (oN i n ?k)) (valC T ?ys False)"
    proof (cases uq)
      case True
      have OBS: "oN i n ?k = ids_as_values (graph_nav_ids G i ?q)"
        using True by (simp add: oN_def graph_nav_observation_def lower_nav_def)
      show ?thesis
        using Rv_obj_set[OF nav_ids_finite, of ?ys D i ?q] True T OBS omega by simp
    next
      case False
      have OBS: "oN i n ?k = graph_bag_nav_values G i ?q"
        using False by (simp add: oN_def graph_nav_observation_def lower_nav_def)
      show ?thesis
        using Rv_obj_bag[OF _ nav_edges_finite, of ?ys D "graph_nav_endpoint G ?q" i ?q] False T OBS omega
        by (simp add: graph_bag_nav_values_def)
    qed
    then show ?thesis using MAT V by simp
  qed
qed

definition scan_plan :: "cname \<Rightarrow> cx_expr" where
  "scan_plan c =
     materialize (OTSet (OTObject c))
       (XMap [(kItems, XCollectNodes ''_o'' (sigma_class_label \<Sigma> c) True (tagObj \<Sigma> c ''_o'')),
              (kBot, XBool False)])"

lemma scan_correct:
  "\<exists>c'. cx_eval \<omega> G \<sigma> (scan_plan c) = Some c' \<and> Rv (OTSet (OTObject c)) (SCollection (oX c)) c'"
proof -
  let ?l = "sigma_class_label \<Sigma> c"
  let ?A = "graph_scan_ids G ?l"
  let ?f = "\<lambda>j. valS (OTObject c) (CVStr j)"
  have FA: "finite ?A" by (rule scan_finite)
  have IM: "image_mset (\<lambda>n. cx_eval \<omega> G ((''_o'', CVNode n) # \<sigma>) (tagObj \<Sigma> c ''_o'')) (mset_set ?A) =
            image_mset (\<lambda>n. Some (?f n)) (mset_set ?A)"
  proof (rule image_mset_cong)
    fix n assume "n \<in># mset_set ?A"
    then have "n \<in> pg_nodes G" using FA by (simp add: graph_scan_ids_def)
    then show "cx_eval \<omega> G ((''_o'', CVNode n) # \<sigma>) (tagObj \<Sigma> c ''_o'') = Some (?f n)"
      by (intro eval_tagObj) simp_all
  qed
  have SC: "{n \<in> pg_nodes G. ?l \<in> pg_node_labels G n} = ?A" by (simp add: graph_scan_ids_def)
  have INNER: "cx_eval \<omega> G \<sigma>
       (XMap [(kItems, XCollectNodes ''_o'' (sigma_class_label \<Sigma> c) True (tagObj \<Sigma> c ''_o'')),
              (kBot, XBool False)]) =
       Some (CVMap [(kItems, CVList (\<omega> (mset_set (?f ` ?A)))), (kBot, CVBool False)])"
    using IM FA by (simp add: SC cy_rows_some)
  have EV: "cx_eval \<omega> G \<sigma> (scan_plan c) = Some (valC (OTSet (OTObject c)) (\<omega> (mset_set (?f ` ?A))) False)"
    unfolding scan_plan_def using eval_materialize[OF INNER] by simp
  have "Rv (OTSet (OTObject c)) (SCollection (ids_as_values ?A))
          (valC (OTSet (OTObject c)) (\<omega> (mset_set (?f ` ?A))) False)"
    by (rule Rv_obj_set[OF FA]) (rule omega)
  then show ?thesis using EV by (simp add: oX_def graph_scan_observation_def)
qed



subsection \<open>Iterators\<close>

lemma ocl_eval_collection_coll:
  "is_collection_type T \<Longrightarrow>
   ocl_eval_collection (Some T) v body comb =
     (case v of SCollection xs \<Rightarrow> comb xs (body (elem_type T)) | _ \<Rightarrow> SUndefined)"
  by (cases T) (simp_all add: ocl_eval_collection_def split: sem_value.split)

lemma sem_forall_bool: "sem_forall xs f = SBool (\<forall>x\<in>set xs. f x = SBool True)"
  by (induction xs) auto

lemma sem_exists_bool: "sem_exists xs f = SBool (\<exists>x\<in>set xs. f x = SBool True)"
  by (induction xs) auto

lemma eval_fromColl:
  assumes "cx_eval \<omega> G \<sigma> e = Some (valC T ys b)"
  shows "cx_eval \<omega> G \<sigma> (fromColl e) = Some (CVMap [(kItems, CVList ys), (kBot, CVBool b)])"
  using assms by (simp add: fromColl_def itemsX_def isB_def valC_def)

text \<open>The body of an iterator, evaluated once per element of the source.\<close>

definition body_ok :: "vname \<Rightarrow> cx_expr \<Rightarrow> ocl_type \<Rightarrow> ocl_type \<Rightarrow> (sem_value \<Rightarrow> sem_value) \<Rightarrow>
                       cy_env \<Rightarrow> bool" where
  "body_ok x body t Tb f \<sigma> \<longleftrightarrow>
     (\<forall>z y tmp c0. temp_name tmp \<longrightarrow> Rv t z y \<longrightarrow>
        (\<exists>c. cx_eval \<omega> G ((vn x, y) # (tmp, c0) # \<sigma>) body = Some c \<and> Rv Tb (f z) c))"

lemma comp_body:
  assumes B: "body_ok x body t Tb f \<sigma>" and TMP: "temp_name tmp"
      and I: "cx_eval \<omega> G ((tmp, c0) # \<sigma>) its = Some (CVList ys)"
      and RL: "list_all2 (Rv t) zs ys"
  shows "\<exists>rs. cx_eval \<omega> G ((tmp, c0) # \<sigma>) (XComp (vn x) its (XBool True) body) = Some (CVList rs) \<and>
              list_all2 (\<lambda>z r. Rv Tb (f z) r) zs rs"
proof -
  have B': "\<And>z y. Rv t z y \<Longrightarrow>
              \<exists>r. cx_eval \<omega> G ((vn x, y) # (tmp, c0) # \<sigma>) body = Some r \<and> Rv Tb (f z) r"
  proof -
    fix z y assume RZ: "Rv t z y"
    have "\<forall>z y tmp c0. temp_name tmp \<longrightarrow> Rv t z y \<longrightarrow>
            (\<exists>c. cx_eval \<omega> G ((vn x, y) # (tmp, c0) # \<sigma>) body = Some c \<and> Rv Tb (f z) c)"
      using B by (simp only: body_ok_def)
    then show "\<exists>r. cx_eval \<omega> G ((vn x, y) # (tmp, c0) # \<sigma>) body = Some r \<and> Rv Tb (f z) r"
      using TMP RZ by blast
  qed
  have L: "list_all2 (\<lambda>z y. \<exists>r. cx_eval \<omega> G ((vn x, y) # (tmp, c0) # \<sigma>) body = Some r \<and> Rv Tb (f z) r) zs ys"
    using RL by (rule list_all2_mono) (rule B')
  obtain rs where RS: "cy_comp (\<lambda>_. Some (CVBool True))
                           (\<lambda>v. cx_eval \<omega> G ((vn x, v) # (tmp, c0) # \<sigma>) body) ys = Some rs"
                  and RL2: "list_all2 (\<lambda>z r. Rv Tb (f z) r) zs rs"
    using cy_comp_map_rel[where p="\<lambda>v. cx_eval \<omega> G ((vn x, v) # (tmp, c0) # \<sigma>) body"
                          and S="\<lambda>z r. Rv Tb (f z) r", OF L] by (elim exE conjE)
  have "cx_eval \<omega> G ((tmp, c0) # \<sigma>) (XComp (vn x) its (XBool True) body) = Some (CVList rs)"
    using I RS by simp
  then show ?thesis using RL2 by blast
qed

lemma Rv_bool_val:
  "Rv OTBool v c \<Longrightarrow> v = SUndefined \<or> (\<exists>b. v = SBool b)"
  using Rv_bool by blast

lemma body_inst:
  assumes "body_ok x body t Tb f \<sigma>" "temp_name tmp" "Rv t z y"
  shows "\<exists>c. cx_eval \<omega> G ((vn x, y) # (tmp, c0) # \<sigma>) body = Some c \<and> Rv Tb (f z) c"
proof -
  have "\<forall>z y tmp c0. temp_name tmp \<longrightarrow> Rv t z y \<longrightarrow>
          (\<exists>c. cx_eval \<omega> G ((vn x, y) # (tmp, c0) # \<sigma>) body = Some c \<and> Rv Tb (f z) c)"
    using assms(1) by (simp only: body_ok_def)
  then show ?thesis using assms(2,3) by blast
qed

definition rowv :: "cy_val \<Rightarrow> cy_val \<Rightarrow> cy_val" where
  "rowv y p = CVMap [(''item'', y), (''predicate'', p)]"

lemma keep_eval:
  assumes "Rv OTBool v p"
  shows "cx_eval \<omega> G ((''_row'', rowv y p) # \<sigma>') (keepX sel (XProp (XVar ''_row'') ''predicate'')) =
         Some (CVBool ((v = SBool True) = sel))"
  using Rv_bool[OF assms]
  by (cases sel) (auto simp: rowv_def defB_def isB_def pay_def valS_def valBotS_def cy_and_def cy_or_def)

lemma filter_body:
  assumes B: "body_ok x pred t OTBool f \<sigma>"
      and FP: "cx_eval \<omega> G \<sigma> src = Some (CVMap [(kItems, CVList ys), (kBot, CVBool b)])"
      and RL: "list_all2 (Rv t) zs ys"
  shows "\<exists>rs. cx_eval \<omega> G \<sigma> (filterPlan sel (vn x) src pred) =
               Some (CVMap [(kItems, CVList rs), (kBot, CVBool b)]) \<and>
              list_all2 (Rv t) (filter (\<lambda>z. (f z = SBool True) = sel) zs) rs"
proof -
  let ?m = "CVMap [(kItems, CVList ys), (kBot, CVBool b)]"
  let ?s1 = "(''_fp'', ?m) # \<sigma>"
  let ?rowe = "bind ''_pr'' pred (XMap [(''item'', XVar (vn x)), (''predicate'', XVar ''_pr'')])"
  let ?S = "\<lambda>z r. \<exists>p y. r = rowv y p \<and> Rv OTBool (f z) p \<and> Rv t z y"
  have L1: "list_all2 (\<lambda>z y. \<exists>r. cx_eval \<omega> G ((vn x, y) # ?s1) ?rowe = Some r \<and> ?S z r) zs ys"
  proof (rule list_all2_mono[OF RL])
    fix z y assume RZ: "Rv t z y"
    obtain p where P: "cx_eval \<omega> G ((vn x, y) # ?s1) pred = Some p" "Rv OTBool (f z) p"
      using body_inst[OF B _ RZ, of "''_fp''" ?m] by auto
    have "cx_eval \<omega> G ((vn x, y) # ?s1) ?rowe = Some (rowv y p)"
      using P(1) by (simp add: rowv_def vn_def)
    then show "\<exists>r. cx_eval \<omega> G ((vn x, y) # ?s1) ?rowe = Some r \<and> ?S z r"
      using P(2) RZ by blast
  qed
  obtain rows where ROWS: "cy_comp (\<lambda>_. Some (CVBool True))
                             (\<lambda>v. cx_eval \<omega> G ((vn x, v) # ?s1) ?rowe) ys = Some rows"
                and RR: "list_all2 ?S zs rows"
    using cy_comp_map_rel[where p="\<lambda>v. cx_eval \<omega> G ((vn x, v) # ?s1) ?rowe" and S="?S", OF L1]
    by (elim exE conjE)
  let ?s2 = "(''_rows'', CVList rows) # ?s1"
  let ?P = "\<lambda>z. (f z = SBool True) = sel"
  have L2: "list_all2 (\<lambda>z r. cx_eval \<omega> G ((''_row'', r) # ?s2) (keepX sel (XProp (XVar ''_row'') ''predicate'')) =
                          Some (CVBool (?P z)) \<and>
                        (?P z \<longrightarrow> (\<exists>r'. cx_eval \<omega> G ((''_row'', r) # ?s2) (XProp (XVar ''_row'') ''item'') =
                                         Some r' \<and> Rv t z r'))) zs rows"
  proof (rule list_all2_mono[OF RR])
    fix z r assume "?S z r"
    then obtain p y where R: "r = rowv y p" "Rv OTBool (f z) p" "Rv t z y" by blast
    have K: "cx_eval \<omega> G ((''_row'', r) # ?s2) (keepX sel (XProp (XVar ''_row'') ''predicate'')) =
             Some (CVBool (?P z))"
      unfolding R(1) by (rule keep_eval[OF R(2)])
    have I: "cx_eval \<omega> G ((''_row'', r) # ?s2) (XProp (XVar ''_row'') ''item'') = Some y"
      using R(1) by (simp add: rowv_def)
    show "cx_eval \<omega> G ((''_row'', r) # ?s2) (keepX sel (XProp (XVar ''_row'') ''predicate'')) =
                          Some (CVBool (?P z)) \<and>
                        (?P z \<longrightarrow> (\<exists>r'. cx_eval \<omega> G ((''_row'', r) # ?s2) (XProp (XVar ''_row'') ''item'') =
                                         Some r' \<and> Rv t z r'))"
      using K I R(3) by blast
  qed
  obtain rs where RS: "cy_comp (\<lambda>v. cx_eval \<omega> G ((''_row'', v) # ?s2) (keepX sel (XProp (XVar ''_row'') ''predicate'')))
                          (\<lambda>v. cx_eval \<omega> G ((''_row'', v) # ?s2) (XProp (XVar ''_row'') ''item'')) rows = Some rs"
              and RL2: "list_all2 (Rv t) (filter ?P zs) rs"
    using cy_comp_rel[where w="\<lambda>v. cx_eval \<omega> G ((''_row'', v) # ?s2) (keepX sel (XProp (XVar ''_row'') ''predicate''))"
                      and p="\<lambda>v. cx_eval \<omega> G ((''_row'', v) # ?s2) (XProp (XVar ''_row'') ''item'')"
                      and P="?P" and S="Rv t", OF L2]
    by (elim exE conjE)
  have "cx_eval \<omega> G \<sigma> (filterPlan sel (vn x) src pred) =
        Some (CVMap [(kItems, CVList rs), (kBot, CVBool b)])"
    using FP ROWS RS by (simp add: filterPlan_def itemsX_def)
  then show ?thesis using RL2 by blast
qed


lemma Rv_coll_intro:
  assumes "is_collection_type T" "\<not> is_collection_type (elem_type T)"
      and "\<And>t. T = OTSet t \<Longrightarrow> distinct xs"
      and "mset zs = mset xs" "list_all2 (Rv (elem_type T)) zs ys"
  shows "Rv T (SCollection xs) (valC T ys False)"
  using assms by (cases T) auto

lemma select_correct:
  assumes SRC: "cx_eval \<omega> G \<sigma> esrc = Some cs" and RS: "Rv T vs cs" and CT: "is_collection_type T"
      and B: "body_ok x pred (elem_type T) OTBool f \<sigma>"
  shows "\<exists>c. cx_eval \<omega> G \<sigma> (materialize T (filterPlan sel (vn x) (fromColl esrc) pred)) = Some c \<and>
             Rv T (case vs of SCollection xs \<Rightarrow> SCollection (filter (\<lambda>z. (f z = SBool True) = sel) xs)
                          | _ \<Rightarrow> SUndefined) c"
  using RS CT
proof (cases rule: Rv_coll_cases)
  case U
  have FC: "cx_eval \<omega> G \<sigma> (fromColl esrc) = Some (CVMap [(kItems, CVList []), (kBot, CVBool True)])"
    using SRC U by (simp add: eval_fromColl)
  obtain rs where "cx_eval \<omega> G \<sigma> (filterPlan sel (vn x) (fromColl esrc) pred) =
                     Some (CVMap [(kItems, CVList rs), (kBot, CVBool True)])"
    using filter_body[OF B FC, of "[]" sel] by auto
  then show ?thesis using U CT eval_materialize by (simp add: valC_def)
next
  case (C xs ys zs)
  have FC: "cx_eval \<omega> G \<sigma> (fromColl esrc) = Some (CVMap [(kItems, CVList ys), (kBot, CVBool False)])"
    using SRC C by (simp add: eval_fromColl)
  obtain rs where EV: "cx_eval \<omega> G \<sigma> (filterPlan sel (vn x) (fromColl esrc) pred) =
                     Some (CVMap [(kItems, CVList rs), (kBot, CVBool False)])"
              and RL: "list_all2 (Rv (elem_type T)) (filter (\<lambda>z. (f z = SBool True) = sel) zs) rs"
    using filter_body[OF B FC C(4), of sel] by blast
  have SC: "\<not> is_collection_type (elem_type T)" using Rv_coll_elem[OF RS CT] C(1) by simp
  have DI: "\<And>t. T = OTSet t \<Longrightarrow> distinct (filter (\<lambda>z. (f z = SBool True) = sel) xs)"
    using RS C(1) by auto
  have "Rv T (SCollection (filter (\<lambda>z. (f z = SBool True) = sel) xs)) (valC T rs False)"
    by (rule Rv_coll_intro[OF CT SC DI]) (use C(3) RL in simp_all)
  then show ?thesis using EV C(1) eval_materialize[OF EV CT] by simp
qed

lemma collect_correct:
  assumes SRC: "cx_eval \<omega> G \<sigma> esrc = Some cs" and RS: "Rv T vs cs" and CT: "is_collection_type T"
      and B: "body_ok x body (elem_type T) U f \<sigma>" and NU: "\<not> is_collection_type U"
  shows "\<exists>c. cx_eval \<omega> G \<sigma> (materialize (OTBag U) (collectPlan (vn x) (fromColl esrc) body)) = Some c \<and>
             Rv (OTBag U) (case vs of SCollection xs \<Rightarrow> SCollection (map f xs) | _ \<Rightarrow> SUndefined) c"
  using RS CT
proof (cases rule: Rv_coll_cases)
  case U
  have FC: "cx_eval \<omega> G \<sigma> (fromColl esrc) = Some (CVMap [(kItems, CVList []), (kBot, CVBool True)])"
    using SRC U by (simp add: eval_fromColl)
  have "cx_eval \<omega> G \<sigma> (collectPlan (vn x) (fromColl esrc) body) =
        Some (CVMap [(kItems, CVList []), (kBot, CVBool True)])"
    using FC by (simp add: collectPlan_def itemsX_def)
  then show ?thesis using U eval_materialize by (simp add: valC_def)
next
  case (C xs ys zs)
  let ?m = "CVMap [(kItems, CVList ys), (kBot, CVBool False)]"
  have FC: "cx_eval \<omega> G \<sigma> (fromColl esrc) = Some ?m"
    using SRC C by (simp add: eval_fromColl)
  have I: "cx_eval \<omega> G ((''_fp'', ?m) # \<sigma>) (itemsX (XVar ''_fp'')) = Some (CVList ys)"
    by (simp add: itemsX_def)
  obtain rs where RS': "cx_eval \<omega> G ((''_fp'', ?m) # \<sigma>) (XComp (vn x) (itemsX (XVar ''_fp'')) (XBool True) body) =
                       Some (CVList rs)"
               and RL: "list_all2 (\<lambda>z r. Rv U (f z) r) zs rs"
    using comp_body[OF B _ I C(4)] by auto
  have EV: "cx_eval \<omega> G \<sigma> (collectPlan (vn x) (fromColl esrc) body) =
            Some (CVMap [(kItems, CVList rs), (kBot, CVBool False)])"
    using FC RS' by (simp add: collectPlan_def)
  have "Rv (OTBag U) (SCollection (map f xs)) (valC (OTBag U) rs False)"
  proof (rule Rv_coll_intro)
    show "mset (map f zs) = mset (map f xs)" using C(3) by simp
    show "list_all2 (Rv (elem_type (OTBag U))) (map f zs) rs" using RL by (simp add: list_all2_map1)
  qed (use NU in simp_all)
  then show ?thesis using C(1) eval_materialize[OF EV] by simp
qed

lemma quantifier_correct:
  assumes SRC: "cx_eval \<omega> G \<sigma> esrc = Some cs" and RS: "Rv T vs cs" and CT: "is_collection_type T"
      and B: "body_ok x pred (elem_type T) OTBool f \<sigma>"
  shows "\<exists>c. cx_eval \<omega> G \<sigma> (quantifier ex (vn x) (fromColl esrc) pred) = Some c \<and>
             Rv OTBool (case vs of SCollection xs \<Rightarrow> (if ex then sem_exists xs f else sem_forall xs f)
                               | _ \<Rightarrow> SUndefined) c"
proof -
  let ?q = "\<lambda>ps. XCase [(XProp (XVar ''_fold'') kBot, botS OTBool),
                  (XAny ''_p'' (XVar ''_preds'') (defB (XVar ''_p'') ex), tagS OTBool (XBool ex)),
                  (XAny ''_q'' (XVar ''_preds'') (isB (XVar ''_q'')), tagS OTBool (XBool False))]
             (tagS OTBool (XBool (\<not> ex)))"
  show ?thesis
    using RS CT
  proof (cases rule: Rv_coll_cases)
    case U
    let ?m = "CVMap [(kItems, CVList []), (kBot, CVBool True)]"
    have FC: "cx_eval \<omega> G \<sigma> (fromColl esrc) = Some ?m"
      using SRC U by (simp add: eval_fromColl)
    show ?thesis using FC U
      by (simp add: quantifier_def itemsX_def valBotS_def)
  next
    case (C xs ys zs)
    let ?m = "CVMap [(kItems, CVList ys), (kBot, CVBool False)]"
    have FC: "cx_eval \<omega> G \<sigma> (fromColl esrc) = Some ?m"
      using SRC C by (simp add: eval_fromColl)
    have I: "cx_eval \<omega> G ((''_fi'', ?m) # \<sigma>) (itemsX (XVar ''_fi'')) = Some (CVList ys)"
      by (simp add: itemsX_def)
    obtain ps where PS: "cx_eval \<omega> G ((''_fi'', ?m) # \<sigma>) (XComp (vn x) (itemsX (XVar ''_fi'')) (XBool True) pred) =
                         Some (CVList ps)"
                and RL: "list_all2 (\<lambda>z r. Rv OTBool (f z) r) zs ps"
      using comp_body[OF B _ I C(4)] by auto
    let ?fold = "CVMap [(''predicates'', CVList ps), (kBot, CVBool False)]"
    have FOLD: "cx_eval \<omega> G \<sigma> (bind ''_fold'' (bind ''_fi'' (fromColl esrc)
                    (XMap [(''predicates'', XComp (vn x) (itemsX (XVar ''_fi'')) (XBool True) pred),
                           (kBot, XProp (XVar ''_fi'') kBot)])) b) =
                cx_eval \<omega> G ((''_fold'', ?fold) # \<sigma>) b" for b
      using FC PS by simp
    let ?s = "(''_preds'', CVList ps) # (''_fold'', ?fold) # \<sigma>"
    have A1: "cx_eval \<omega> G ?s (XAny ''_p'' (XVar ''_preds'') (defB (XVar ''_p'') ex)) =
              Some (CVBool (\<exists>z\<in>set zs. f z = SBool ex))"
    proof -
      have "list_all2 (\<lambda>z p. cx_eval \<omega> G ((''_p'', p) # ?s) (defB (XVar ''_p'') ex) =
                             Some (CVBool (f z = SBool ex))) zs ps"
      proof (rule list_all2_mono[OF RL])
        fix z p assume "Rv OTBool (f z) p"
        then show "cx_eval \<omega> G ((''_p'', p) # ?s) (defB (XVar ''_p'') ex) = Some (CVBool (f z = SBool ex))"
          using Rv_bool[of "f z" p]
          by (auto simp: defB_def isB_def pay_def valS_def valBotS_def cy_and_def)
      qed
      then show ?thesis by (simp add: cy_any_rel)
    qed
    have A2: "cx_eval \<omega> G ?s (XAny ''_q'' (XVar ''_preds'') (isB (XVar ''_q''))) =
              Some (CVBool (\<exists>z\<in>set zs. f z = SUndefined))"
    proof -
      have "list_all2 (\<lambda>z p. cx_eval \<omega> G ((''_q'', p) # ?s) (isB (XVar ''_q'')) =
                             Some (CVBool (f z = SUndefined))) zs ps"
      proof (rule list_all2_mono[OF RL])
        fix z p assume R: "Rv OTBool (f z) p"
        have "cy_get G p kBot = Some (CVBool (f z = SUndefined))" by (rule Rv_flag[OF R])
        then show "cx_eval \<omega> G ((''_q'', p) # ?s) (isB (XVar ''_q'')) = Some (CVBool (f z = SUndefined))"
          by (simp add: isB_def)
      qed
      then show ?thesis by (simp add: cy_any_rel)
    qed
    have VALS: "\<forall>z\<in>set zs. f z = SUndefined \<or> (\<exists>b. f z = SBool b)"
    proof
      fix z assume Z: "z \<in> set zs"
      obtain p where "Rv OTBool (f z) p"
        using list_all2_left_ex[OF RL Z] by (elim exE)
      then show "f z = SUndefined \<or> (\<exists>b. f z = SBool b)" by (rule Rv_bool_val)
    qed
    have SZ: "set zs = set xs" using C(3) by (rule Rl_set)
    have RES: "(if ex then sem_exists xs f else sem_forall xs f) =
               SBool (if \<exists>z\<in>set zs. f z = SBool ex then ex
                      else if \<exists>z\<in>set zs. f z = SUndefined then False else \<not> ex)"
    proof (cases ex)
      case True
      then show ?thesis using SZ by (auto simp: sem_exists_bool)
    next
      case False
      have EQ: "(\<forall>x\<in>set xs. f x = SBool True) \<longleftrightarrow>
                \<not> (\<exists>z\<in>set xs. f z = SBool False) \<and> \<not> (\<exists>z\<in>set xs. f z = SUndefined)"
      proof
        assume "\<forall>x\<in>set xs. f x = SBool True"
        then show "\<not> (\<exists>z\<in>set xs. f z = SBool False) \<and> \<not> (\<exists>z\<in>set xs. f z = SUndefined)" by auto
      next
        assume H: "\<not> (\<exists>z\<in>set xs. f z = SBool False) \<and> \<not> (\<exists>z\<in>set xs. f z = SUndefined)"
        show "\<forall>x\<in>set xs. f x = SBool True"
        proof
          fix x assume X: "x \<in> set xs"
          then have "f x = SUndefined \<or> (\<exists>b. f x = SBool b)" using VALS SZ by blast
          then show "f x = SBool True"
          proof (elim disjE exE)
            assume "f x = SUndefined" then show ?thesis using H X by blast
          next
            fix b assume FB: "f x = SBool b"
            then show ?thesis using H X by (cases b) auto
          qed
        qed
      qed
      show ?thesis using False SZ EQ by (simp add: sem_forall_bool)
    qed
    show ?thesis
      using FOLD[of "bind ''_preds'' (XProp (XVar ''_fold'') ''predicates'') (?q ps)"] A1 A2 RES C(1)
      by (simp add: quantifier_def valS_def)
  qed
qed

end

end
