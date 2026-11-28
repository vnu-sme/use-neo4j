theory OclCypherCorrectness
  imports CypherSemantics
begin

section \<open>End-to-end correctness: OCL source expressions versus generated Cypher expressions\<close>

text \<open>
  This theory states the final correctness result directly between the two
  ends of the pipeline:

    source side:  eval_ocl      -- direct evaluation of the source OCL AST
                                   (OclSourceSemantics), independent of Core/Q;
    target side:  eval_cy_expr  -- evaluation of the generated Cypher AST
                                   (CypherSemantics).

  The resolved OCL Core and the intermediate query AST Q occur only inside the
  proofs, as intermediate steps.  The translation of a single expression is the
  composition actually used by compile_cypher (lemma compile_cypher_predicate).
\<close>

definition compile_ocl_expr ::
  "rep_spec \<Rightarrow> ocl_model \<Rightarrow> cname \<Rightarrow> type_env \<Rightarrow> ocl_expr \<Rightarrow> cy_expr" where
  "compile_ocl_expr \<Sigma> M C \<Gamma> e = realize_expr (lower_expr \<Sigma> (resolve_expr M C \<Gamma> e))"

lemma compile_cypher_predicate:
  assumes "compile_cypher \<Sigma> M I = Some cq"
  shows "cy_predicate cq = compile_ocl_expr \<Sigma> M (inv_context I) [] (inv_body I)"
  using assms
  unfolding compile_cypher_def compile_invariant_def front_def lower_invariant_def
    realize_query_def compile_ocl_expr_def
  by (auto split: if_splits option.splits)


subsection \<open>Expression level, for any adequate pair of observations\<close>

context adequate_observations
begin

theorem ocl_cypher_expr_equivalence:
  assumes "infer_type M C \<Gamma> e = Some t"
  shows "eval_cy_expr graph_attr (\<lambda>i n. graph_nav i (query_nav_of_cy n)) graph_scan
           s \<rho> (compile_ocl_expr \<Sigma> M C \<Gamma> e) =
         eval_ocl M C \<Gamma> source_attr source_nav source_scan s \<rho> e"
  unfolding compile_ocl_expr_def
  by (simp add: realize_expr_preserves_value lower_expr_semantic_preservation
                resolve_expr_preserves_source_value[OF assms])

end


subsection \<open>Expression level, on the graph generated from a snapshot\<close>

lemma cypher_graph_nav_observation_eq:
  "cypher_graph_nav_observation G = (\<lambda>i n. graph_nav_observation G i (query_nav_of_cy n))"
  by (simp add: fun_eq_iff cypher_graph_nav_observation_def)

theorem ocl_cypher_expr_correct:
  assumes "infer_type M C \<Gamma> e = Some t"
  shows "eval_cy_expr
           (graph_attr_observation (build \<Sigma> M S))
           (cypher_graph_nav_observation (build \<Sigma> M S))
           (graph_scan_observation (build \<Sigma> M S))
           s \<rho> (compile_ocl_expr \<Sigma> M C \<Gamma> e) =
         eval_ocl M C \<Gamma>
           (snapshot_attr_observation \<Sigma> M S)
           (snapshot_nav_observation \<Sigma> S)
           (snapshot_scan_observation \<Sigma> M S)
           s \<rho> e"
  unfolding cypher_graph_nav_observation_eq compile_ocl_expr_def
  by (simp add: realize_expr_preserves_value
                build_semantics.lower_expr_semantic_preservation
                resolve_expr_preserves_source_value[OF assms])


subsection \<open>Invariant level: every object gets the same value on both sides\<close>

theorem ocl_cypher_invariant_value:
  assumes COMPILE: "compile_cypher \<Sigma> M I = Some cq"
  shows "eval_cy_expr
           (graph_attr_observation (build \<Sigma> M S))
           (cypher_graph_nav_observation (build \<Sigma> M S))
           (graph_scan_observation (build \<Sigma> M S))
           i [] (cy_predicate cq) =
         eval_ocl M (inv_context I) []
           (snapshot_attr_observation \<Sigma> M S)
           (snapshot_nav_observation \<Sigma> S)
           (snapshot_scan_observation \<Sigma> M S)
           i [] (inv_body I)"
proof -
  obtain q where Q: "compile_invariant \<Sigma> M I = Some q"
    using COMPILE unfolding compile_cypher_def by (auto split: option.splits)
  obtain CI where F: "front M I = Some CI"
    using Q unfolding compile_invariant_def by (auto split: if_splits option.splits)
  have T: "infer_type M (inv_context I) [] (inv_body I) = Some OTBool"
    using front_success_implies_invariant_wf[OF F] by (simp add: invariant_wf_def)
  show ?thesis
    using ocl_cypher_expr_correct[OF T] compile_cypher_predicate[OF COMPILE] by simp
qed


subsection \<open>Final theorem: OCL evaluation and Cypher evaluation give the same result\<close>

theorem ocl_cypher_correct:
  assumes ADMISSIBLE: "build_admissible \<Sigma> M S"
      and COMPILE: "compile_cypher \<Sigma> M I = Some cq"
  shows "graph_conforms MM_Graph (build \<Sigma> M S) \<and>
         bij_betw obj_id (snap_objects S) (pg_nodes (build \<Sigma> M S)) \<and>
         cy_predicate cq = compile_ocl_expr \<Sigma> M (inv_context I) [] (inv_body I) \<and>
         (\<forall>i. eval_cy_expr
                (graph_attr_observation (build \<Sigma> M S))
                (cypher_graph_nav_observation (build \<Sigma> M S))
                (graph_scan_observation (build \<Sigma> M S))
                i [] (cy_predicate cq) =
              eval_ocl M (inv_context I) []
                (snapshot_attr_observation \<Sigma> M S)
                (snapshot_nav_observation \<Sigma> S)
                (snapshot_scan_observation \<Sigma> M S)
                i [] (inv_body I)) \<and>
         cypher_violations
           (graph_attr_observation (build \<Sigma> M S))
           (cypher_graph_nav_observation (build \<Sigma> M S))
           (graph_scan_observation (build \<Sigma> M S))
           cq (cypher_graph_context_ids (build \<Sigma> M S) cq) =
         snapshot_ocl_violations \<Sigma> M S I \<and>
         cypher_result_ids (build \<Sigma> M S) cq = snapshot_ocl_violations \<Sigma> M S I"
proof -
  obtain q where Q: "compile_invariant \<Sigma> M I = Some q" and CQ: "cq = realize_query q"
    using COMPILE unfolding compile_cypher_def by (auto split: option.splits)
  obtain CI where F: "front M I = Some CI"
    using Q unfolding compile_invariant_def by (auto split: if_splits option.splits)
  have SRC: "build_semantics.ocl_violations TYPE(ocl_expr) \<Sigma> M S M I
               (source_context_ids \<Sigma> M S CI) = snapshot_ocl_violations \<Sigma> M S I"
    by (rule snapshot_direct_violations_agree[OF F])
  have VIOL: "cypher_violations
           (graph_attr_observation (build \<Sigma> M S))
           (cypher_graph_nav_observation (build \<Sigma> M S))
           (graph_scan_observation (build \<Sigma> M S))
           cq (cypher_graph_context_ids (build \<Sigma> M S) cq) =
         snapshot_ocl_violations \<Sigma> M S I"
    using compiled_cypher_ast_preserves_violations[OF ADMISSIBLE Q] F SRC CQ by auto
  have IDS: "cypher_result_ids (build \<Sigma> M S) cq = snapshot_ocl_violations \<Sigma> M S I"
    using compiled_cypher_ast_returns_violation_ids[OF ADMISSIBLE Q] F SRC CQ by auto
  have GRAPH: "graph_conforms MM_Graph (build \<Sigma> M S) \<and>
               bij_betw obj_id (snap_objects S) (pg_nodes (build \<Sigma> M S))"
    using transformation_correct[OF ADMISSIBLE Q] by blast
  show ?thesis
    using GRAPH compile_cypher_predicate[OF COMPILE]
          ocl_cypher_invariant_value[OF COMPILE] VIOL IDS by blast
qed

end
