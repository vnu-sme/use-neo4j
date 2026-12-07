theory TaggedEndToEnd
  imports TaggedCorrectness
begin

section \<open>End-to-end: the tagged query on the built graph returns the native violations\<close>

text \<open>
  The graph produced by build Sigma M S, for an admissible model and snapshot,
  satisfies the assumptions of the locale tagged_graph.  The locale is
  therefore not vacuous, and its query theorem transfers to the native
  (snapshot-reading) OCL semantics of the Independent session.
\<close>

lemma build_attr_typed:
  assumes ADM: "build_admissible \<Sigma> M S"
      and AR: "attribute_resolves M c a"
      and PT: "ocl_type_of_model_type (attr_type (resolved_attribute M c a)) \<in> {OTBool, OTInt, OTReal, OTString}"
      and P: "pg_node_properties (build \<Sigma> M S) i
                (sigma_attr_key \<Sigma> (attr_key_of (resolved_attribute M c a))) = Some q"
  shows "spay (ocl_type_of_model_type (attr_type (resolved_attribute M c a))) (pg_value_sem q) =
         Some (cy_of_pg q)"
proof -
  let ?d = "resolved_attribute M c a"
  let ?ak = "attr_key_of ?d"
  have SNAP: "snapshot_conforms M S" and SUP: "builder_supported_model M"
      and MOD: "model_conforms MM_Class M"
    using ADM unfolding build_admissible_def by blast+
  have DM: "?d \<in> model_attributes M" by (rule attribute_resolves_declared[OF AR])
  have DECL: "?ak \<in> attr_key_of ` model_attributes M" using DM by blast
  have P': "(if attr_applicable_at M S i ?ak then
               (case scalar_value_of (slot_values (the_slot S i ?ak)) of
                  None \<Rightarrow> None | Some v \<Rightarrow> value_to_pg v)
             else None) = Some q"
    using P build_node_property_declared_attr[OF ADM DECL] by simp
  then have APP: "attr_applicable_at M S i ?ak" by (simp split: if_splits)
  obtain v where SV: "scalar_value_of (slot_values (the_slot S i ?ak)) = Some v"
      and VQ: "value_to_pg v = Some q"
    using P' APP by (auto split: option.splits)
  have SH: "the_slot S i ?ak \<in> snap_slots S" "slot_attr (the_slot S i ?ak) = ?ak"
    using applicable_slot_shape[OF SNAP SUP APP] by blast+
  have VS: "v \<in> set (slot_values (the_slot S i ?ak))"
    using SV by (cases "slot_values (the_slot S i ?ak)" rule: scalar_value_of.cases) auto
  obtain a' where A': "a' \<in> model_attributes M" "attr_key_of a' = ?ak"
      and VC: "\<forall>v\<in>set (slot_values (the_slot S i ?ak)). value_conforms M S (attr_type a') v"
    using snapshot_conforms_slot_wf[OF SNAP SH(1), unfolded slot_wf_def] SH(2) by metis
  have UQ: "unique_by attr_key_of (model_attributes M)"
    using MOD unfolding model_conforms_def by blast
  have "a' = ?d" using UQ A' DM unfolding unique_by_def by blast
  then have VCD: "value_conforms M S (attr_type ?d) v" using VC VS by simp
  obtain p where AP: "attr_type ?d = Primitive p"
    using PT by (cases "attr_type ?d") auto
  show ?thesis
    using VCD VQ AP by (cases p; cases v) auto
qed

lemma build_tagged_graph:
  assumes ADM: "build_admissible \<Sigma> M S" and OM: "\<And>m. mset (\<omega> m) = m"
  shows "tagged_graph \<Sigma> M (build \<Sigma> M S) \<omega>"
proof -
  have SNAP: "snapshot_conforms M S" using ADM unfolding build_admissible_def by blast
  show ?thesis
  proof
    show "\<And>m. mset (\<omega> m) = m" by (rule OM)
    show "finite (pg_nodes (build \<Sigma> M S))" by (rule build_finite_nodes[OF SNAP])
    show "finite (pg_edges (build \<Sigma> M S))" by (rule build_finite_edges[OF SNAP])
    show "\<And>e. e \<in> pg_edges (build \<Sigma> M S) \<Longrightarrow> pg_source (build \<Sigma> M S) e \<in> pg_nodes (build \<Sigma> M S)"
      using build_edge_endpoint_nodes[OF SNAP] by simp
    show "\<And>e. e \<in> pg_edges (build \<Sigma> M S) \<Longrightarrow> pg_target (build \<Sigma> M S) e \<in> pg_nodes (build \<Sigma> M S)"
      using build_edge_endpoint_nodes[OF SNAP] by simp
    show "\<And>n. n \<in> pg_nodes (build \<Sigma> M S) \<Longrightarrow>
            pg_node_properties (build \<Sigma> M S) n (sigma_id_key \<Sigma>) = Some (PGVString n)"
      by (simp add: build_node_property_def)
    show "\<And>n k. n \<notin> pg_nodes (build \<Sigma> M S) \<Longrightarrow> pg_node_properties (build \<Sigma> M S) n k = None"
      by (simp add: build_node_property_def)
    show "\<And>c a i q. attribute_resolves M c a \<Longrightarrow>
            ocl_type_of_model_type (attr_type (resolved_attribute M c a)) \<in> {OTBool, OTInt, OTReal, OTString} \<Longrightarrow>
            pg_node_properties (build \<Sigma> M S) i (sigma_attr_key \<Sigma> (attr_key_of (resolved_attribute M c a))) =
              Some q \<Longrightarrow>
            spay (ocl_type_of_model_type (attr_type (resolved_attribute M c a))) (pg_value_sem q) =
              Some (cy_of_pg q)"
      using build_attr_typed[OF ADM] by blast
  qed
qed

lemma tagged_compile_success:
  assumes "tagged_compile \<Sigma> M I = Some q"
  shows "q = tagged_query \<Sigma> M I"
    and "infer_type M (inv_context I) [] (inv_body I) = Some OTBool"
    and "supported_expr M (inv_context I) [] (inv_body I)"
    and "cy_profile M (inv_context I) [] (inv_body I)"
    and "inv_context I \<in> class_names M"
proof -
  have C: "compile_cypher \<Sigma> M I \<noteq> None" and P: "cy_profile M (inv_context I) [] (inv_body I)"
      and Q: "q = tagged_query \<Sigma> M I"
    using assms unfolding tagged_compile_def by (auto split: if_splits)
  obtain cq where CQ: "compile_cypher \<Sigma> M I = Some cq" using C by blast
  obtain q0 where Q0: "compile_invariant \<Sigma> M I = Some q0"
    using CQ unfolding compile_cypher_def by (auto split: option.splits)
  show "q = tagged_query \<Sigma> M I" by (rule Q)
  show "infer_type M (inv_context I) [] (inv_body I) = Some OTBool"
    by (rule compile_success_has_boolean_source_body[OF Q0])
  show "supported_expr M (inv_context I) [] (inv_body I)"
    by (rule compile_success_has_supported_source_body[OF Q0])
  show "cy_profile M (inv_context I) [] (inv_body I)" by (rule P)
  show "inv_context I \<in> class_names M" by (rule compile_cypher_context_declared[OF CQ])
qed

theorem tagged_cypher_correct:
  assumes ADM: "build_admissible \<Sigma> M S"
      and COMP: "tagged_compile \<Sigma> M I = Some q"
      and OM: "\<And>m. mset (\<omega> m) = m"
  shows "cx_run \<omega> (build \<Sigma> M S) q = Some (CVStr ` native_ocl_violations M S I)"
proof -
  interpret tagged_graph \<Sigma> M "build \<Sigma> M S" \<omega> by (rule build_tagged_graph[OF ADM OM])
  have SNAP: "snapshot_conforms M S" and REP: "rep_spec_wf \<Sigma> M"
    using ADM unfolding build_admissible_def by blast+
  note TC = tagged_compile_success[OF COMP]
  have OA: "oA = snapshot_attr_observation \<Sigma> M S"
    by (intro ext) (simp add: oA_def build_attr_observation_adequate)
  have ON: "oN = snapshot_nav_observation \<Sigma> S"
    by (intro ext) (simp add: oN_def build_nav_observation_adequate)
  have OX: "oX = snapshot_scan_observation \<Sigma> M S"
    by (intro ext) (simp add: oX_def build_scan_observation_adequate)
  have SCAN: "graph_scan_ids (build \<Sigma> M S) (sigma_class_label \<Sigma> (inv_context I)) =
              native_instances M S (inv_context I)"
    using build_class_scan_exact[OF REP TC(5)] native_instances_eq_snapshot_instance_ids[OF SNAP]
    by simp
  have "cx_run \<omega> (build \<Sigma> M S) q =
        Some (CVStr ` {i \<in> graph_scan_ids (build \<Sigma> M S) (sigma_class_label \<Sigma> (inv_context I)).
                         eval_ocl M (inv_context I) [] oA oN oX i [] (inv_body I) \<noteq> SBool True})"
    using query_correct[OF TC(2) TC(3) TC(4)] TC(1) by simp
  also have "\<dots> = Some (CVStr ` native_ocl_violations M S I)"
    unfolding OA ON OX SCAN native_ocl_violations_def eval_ocl_snapshot_native[OF ADM] ..
  finally show ?thesis .
qed

text \<open>The row-order oracle is not a restriction: an enumeration with the
  required property exists.\<close>

lemma row_order_exists: "\<exists>\<omega> :: cy_val multiset \<Rightarrow> cy_val list. \<forall>m. mset (\<omega> m) = m"
proof -
  have "\<forall>m :: cy_val multiset. \<exists>xs. mset xs = m" by (metis ex_mset)
  then show ?thesis by metis
qed

end
