theory CypherSemantics
  imports Adequacy OclSourceCorrectness
begin

section \<open>Semantics of the restricted Cypher AST\<close>

text \<open>
  This is an interpretation of the formal Cypher AST over the graph
  observations already used by the Q semantics.  It establishes the AST
  realization boundary.  It is not a semantics of serialized Cypher text or
  of Neo4j execution; those require a concrete printer and a separate
  target-language adequacy argument.
\<close>

fun query_direction_of_cy :: "cy_traversal \<Rightarrow> traversal_direction" where
  "query_direction_of_cy CyOut = TraverseOut"
| "query_direction_of_cy CyIn = TraverseIn"

definition query_nav_of_cy :: "cy_nav \<Rightarrow> query_nav" where
  "query_nav_of_cy n =
     \<lparr> qn_relationship_type = cy_rel_type n,
       qn_traversal = query_direction_of_cy (cy_direction n),
       qn_target_label = cy_target_label n,
       qn_collection_kind = cy_kind n \<rparr>"

lemma query_nav_of_realize_nav[simp]:
  "query_nav_of_cy (realize_nav n) = n"
  by (cases "qn_traversal n")
     (simp_all add: query_nav_of_cy_def realize_nav_def)

primrec eval_cy_expr ::
  "(oid \<Rightarrow> property_key \<Rightarrow> sem_value) \<Rightarrow>
   (oid \<Rightarrow> cy_nav \<Rightarrow> sem_value list) \<Rightarrow>
   (graph_label \<Rightarrow> sem_value list) \<Rightarrow>
   oid \<Rightarrow> sem_env \<Rightarrow> cy_expr \<Rightarrow> sem_value" where
  "eval_cy_expr A N X s \<rho> (CyBool b) = SBool b"
| "eval_cy_expr A N X s \<rho> (CyInt i) = SInt i"
| "eval_cy_expr A N X s \<rho> (CyReal r) = SReal r"
| "eval_cy_expr A N X s \<rho> (CyString x) = SString x"
| "eval_cy_expr A N X s \<rho> CySelf = SObject s"
| "eval_cy_expr A N X s \<rho> (CyVar x) = sem_lookup \<rho> x"
| "eval_cy_expr A N X s \<rho> (CyLet x e b) =
     eval_cy_expr A N X s ((x, eval_cy_expr A N X s \<rho> e)#\<rho>) b"
| "eval_cy_expr A N X s \<rho> (CyCase c t e) =
     (case eval_cy_expr A N X s \<rho> c of
        SBool True \<Rightarrow> eval_cy_expr A N X s \<rho> t
      | SBool False \<Rightarrow> eval_cy_expr A N X s \<rho> e
      | _ \<Rightarrow> SUndefined)"
| "eval_cy_expr A N X s \<rho> (CyProperty e k) =
     (case eval_cy_expr A N X s \<rho> e of
        SObject i \<Rightarrow> A i k | _ \<Rightarrow> SUndefined)"
| "eval_cy_expr A N X s \<rho> (CyNavOne e n) =
     (case eval_cy_expr A N X s \<rho> e of
        SObject i \<Rightarrow> (case N i n of [v] \<Rightarrow> v | _ \<Rightarrow> SUndefined)
      | _ \<Rightarrow> SUndefined)"
| "eval_cy_expr A N X s \<rho> (CyNavMany e n) =
     (case eval_cy_expr A N X s \<rho> e of
        SObject i \<Rightarrow> SCollection (N i n) | _ \<Rightarrow> SUndefined)"
| "eval_cy_expr A N X s \<rho> (CyScan l) = SCollection (X l)"
| "eval_cy_expr A N X s \<rho> (CyUnary op e) =
     sem_unary op (eval_cy_expr A N X s \<rho> e)"
| "eval_cy_expr A N X s \<rho> (CyBinary op a b) =
     sem_binary op (eval_cy_expr A N X s \<rho> a) (eval_cy_expr A N X s \<rho> b)"
| "eval_cy_expr A N X s \<rho> (CyFilter src x b) =
     (case eval_cy_expr A N X s \<rho> src of
        SCollection xs \<Rightarrow>
          SCollection (sem_select xs (\<lambda>v. eval_cy_expr A N X s ((x,v)#\<rho>) b))
      | _ \<Rightarrow> SUndefined)"
| "eval_cy_expr A N X s \<rho> (CyCollect src x b) =
     (case eval_cy_expr A N X s \<rho> src of
        SCollection xs \<Rightarrow>
          SCollection (map (\<lambda>v. eval_cy_expr A N X s ((x,v)#\<rho>) b) xs)
      | _ \<Rightarrow> SUndefined)"
| "eval_cy_expr A N X s \<rho> (CyForAll3 src x b) =
     (case eval_cy_expr A N X s \<rho> src of
        SCollection xs \<Rightarrow>
          sem_forall xs (\<lambda>v. eval_cy_expr A N X s ((x,v)#\<rho>) b)
      | _ \<Rightarrow> SUndefined)"
| "eval_cy_expr A N X s \<rho> (CyExists3 src x b) =
     (case eval_cy_expr A N X s \<rho> src of
        SCollection xs \<Rightarrow>
          sem_exists xs (\<lambda>v. eval_cy_expr A N X s ((x,v)#\<rho>) b)
      | _ \<Rightarrow> SUndefined)"

theorem realize_expr_preserves_value:
  "eval_cy_expr A (\<lambda>i n. N i (query_nav_of_cy n)) X s \<rho> (realize_expr e) =
   eval_query A N X s \<rho> e"
proof (induction e arbitrary: s \<rho>)
  case (QIf c t f)
  then show ?case by (simp split: sem_value.splits bool.splits)
next
  case (QProperty e k)
  then show ?case by (simp split: sem_value.splits)
next
  case (QNavOne e n)
  then show ?case by (simp split: sem_value.splits list.splits)
next
  case (QNavMany e n)
  then show ?case by (simp split: sem_value.splits)
next
  case (QFilter src x b)
  then show ?case by (simp split: sem_value.splits)
next
  case (QCollect src x b)
  then show ?case by (simp split: sem_value.splits)
next
  case (QForAll3 src x b)
  then show ?case by (simp split: sem_value.splits)
next
  case (QExists3 src x b)
  then show ?case by (simp split: sem_value.splits)
qed simp_all

definition cypher_violations ::
  "(oid \<Rightarrow> property_key \<Rightarrow> sem_value) \<Rightarrow>
   (oid \<Rightarrow> cy_nav \<Rightarrow> sem_value list) \<Rightarrow>
   (graph_label \<Rightarrow> sem_value list) \<Rightarrow>
   cypher_query \<Rightarrow> oid set \<Rightarrow> oid set" where
  "cypher_violations A N X cq context =
     {i \<in> context.
       if cy_keep_non_true cq then
         eval_cy_expr A N X i [] (cy_predicate cq) \<noteq> SBool True
       else eval_cy_expr A N X i [] (cy_predicate cq) = SBool True}"

theorem realize_query_preserves_violations:
  "cypher_violations A (\<lambda>i n. N i (query_nav_of_cy n)) X
       (realize_query q) context =
   {i \<in> context. eval_query A N X i [] (query_predicate q) \<noteq> SBool True}"
  by (auto simp: cypher_violations_def realize_query_def
                 realize_expr_preserves_value)

definition cypher_graph_nav_observation ::
  "(oid, 'e) property_graph \<Rightarrow> oid \<Rightarrow> cy_nav \<Rightarrow> sem_value list" where
  "cypher_graph_nav_observation G i n =
     graph_nav_observation G i (query_nav_of_cy n)"

definition cypher_graph_context_ids ::
  "(oid, 'e) property_graph \<Rightarrow> cypher_query \<Rightarrow> oid set" where
  "cypher_graph_context_ids G cq = graph_scan_ids G (cy_context_label cq)"

definition cypher_result_ids ::
  "(oid, 'e) property_graph \<Rightarrow> cypher_query \<Rightarrow> oid set" where
  "cypher_result_ids G cq =
     {j. \<exists>i \<in> cypher_violations
                    (graph_attr_observation G)
                    (cypher_graph_nav_observation G)
                    (graph_scan_observation G)
                    cq (cypher_graph_context_ids G cq).
          pg_node_properties G i (cy_return_id_key cq) = Some (PGVString j)}"

lemma generated_id_property:
  assumes "i \<in> pg_nodes (build \<Sigma> M S)"
  shows "pg_node_properties (build \<Sigma> M S) i (sigma_id_key \<Sigma>) =
         Some (PGVString i)"
  using assms by (simp add: build_node_property_def)

lemma realized_result_ids_are_selected_ids:
  assumes ID: "query_return_id_key q = sigma_id_key \<Sigma>"
  shows "cypher_result_ids (build \<Sigma> M S) (realize_query q) =
   cypher_violations
     (graph_attr_observation (build \<Sigma> M S))
     (cypher_graph_nav_observation (build \<Sigma> M S))
     (graph_scan_observation (build \<Sigma> M S))
     (realize_query q)
     (cypher_graph_context_ids (build \<Sigma> M S) (realize_query q))"
proof -
  let ?S = "cypher_violations
      (graph_attr_observation (build \<Sigma> M S))
      (cypher_graph_nav_observation (build \<Sigma> M S))
      (graph_scan_observation (build \<Sigma> M S))
      (realize_query q)
      (cypher_graph_context_ids (build \<Sigma> M S) (realize_query q))"
  have SUB: "?S \<subseteq> pg_nodes (build \<Sigma> M S)"
    unfolding cypher_violations_def cypher_graph_context_ids_def graph_scan_ids_def
    by auto
  have ID_PROP:
    "\<And>i. i \<in> ?S \<Longrightarrow>
      pg_node_properties (build \<Sigma> M S) i
        (cy_return_id_key (realize_query q)) = Some (PGVString i)"
  proof -
    fix i assume I: "i \<in> ?S"
    have "i \<in> pg_nodes (build \<Sigma> M S)" using SUB I by blast
    then have "pg_node_properties (build \<Sigma> M S) i (sigma_id_key \<Sigma>) =
               Some (PGVString i)"
      by (rule generated_id_property)
    then show "pg_node_properties (build \<Sigma> M S) i
                 (cy_return_id_key (realize_query q)) = Some (PGVString i)"
      using ID by simp
  qed
  show ?thesis unfolding cypher_result_ids_def using ID_PROP by auto
qed

theorem compiled_cypher_ast_preserves_violations:
  assumes "build_admissible \<Sigma> M S"
      and "compile_invariant \<Sigma> M I = Some q"
  shows "\<exists>CI. front M I = Some CI \<and>
    cypher_violations
      (graph_attr_observation (build \<Sigma> M S))
      (cypher_graph_nav_observation (build \<Sigma> M S))
      (graph_scan_observation (build \<Sigma> M S))
      (realize_query q)
      (cypher_graph_context_ids (build \<Sigma> M S) (realize_query q)) =
    build_semantics.ocl_violations
      TYPE(ocl_expr) \<Sigma> M S M I (source_context_ids \<Sigma> M S CI)"
proof -
  obtain CI where F: "front M I = Some CI" and Q: "q = lower_invariant \<Sigma> CI"
      and EQ: "build_semantics.query_violations
        TYPE(ocl_expr) \<Sigma> M S q
        (target_context_ids \<Sigma> (build \<Sigma> M S) q) =
        build_semantics.ocl_violations
          TYPE(ocl_expr) \<Sigma> M S M I (source_context_ids \<Sigma> M S CI)"
    using compiled_build_preserves_violations[OF assms(2)] by blast
  have "cypher_violations
      (graph_attr_observation (build \<Sigma> M S))
      (cypher_graph_nav_observation (build \<Sigma> M S))
      (graph_scan_observation (build \<Sigma> M S))
      (realize_query q)
      (cypher_graph_context_ids (build \<Sigma> M S) (realize_query q)) =
    build_semantics.query_violations
      TYPE(ocl_expr) \<Sigma> M S q
      (target_context_ids \<Sigma> (build \<Sigma> M S) q)"
    unfolding cypher_graph_nav_observation_def cypher_graph_context_ids_def
      target_context_ids_def build_semantics.query_violations_def
    by (simp add: realize_query_preserves_violations)
  with F EQ show ?thesis by blast
qed

corollary transformation_correct_cypher_ast:
  assumes ADMISSIBLE: "build_admissible \<Sigma> M S"
      and COMPILE: "compile_invariant \<Sigma> M I = Some q"
  shows "graph_conforms MM_Graph (build \<Sigma> M S) \<and>
         bij_betw obj_id (snap_objects S) (pg_nodes (build \<Sigma> M S)) \<and>
         (\<exists>CI. front M I = Some CI \<and>
           cypher_violations
             (graph_attr_observation (build \<Sigma> M S))
             (cypher_graph_nav_observation (build \<Sigma> M S))
             (graph_scan_observation (build \<Sigma> M S))
             (realize_query q)
             (cypher_graph_context_ids (build \<Sigma> M S) (realize_query q)) =
           build_semantics.ocl_violations
             TYPE(ocl_expr) \<Sigma> M S M I (source_context_ids \<Sigma> M S CI))"
  using transformation_correct[OF assms]
        compiled_cypher_ast_preserves_violations[OF assms]
  by blast

corollary compiled_cypher_ast_returns_violation_ids:
  assumes "build_admissible \<Sigma> M S"
      and "compile_invariant \<Sigma> M I = Some q"
  shows "\<exists>CI. front M I = Some CI \<and>
    cy_return_distinct (realize_query q) \<and>
    cypher_result_ids (build \<Sigma> M S) (realize_query q) =
    build_semantics.ocl_violations
      TYPE(ocl_expr) \<Sigma> M S M I (source_context_ids \<Sigma> M S CI)"
proof -
  obtain CI where F: "front M I = Some CI"
      and EQ: "cypher_violations
        (graph_attr_observation (build \<Sigma> M S))
        (cypher_graph_nav_observation (build \<Sigma> M S))
        (graph_scan_observation (build \<Sigma> M S))
        (realize_query q)
        (cypher_graph_context_ids (build \<Sigma> M S) (realize_query q)) =
        build_semantics.ocl_violations
          TYPE(ocl_expr) \<Sigma> M S M I (source_context_ids \<Sigma> M S CI)"
    using compiled_cypher_ast_preserves_violations[OF assms] by blast
  have ID: "cypher_result_ids (build \<Sigma> M S) (realize_query q) =
      cypher_violations
        (graph_attr_observation (build \<Sigma> M S))
        (cypher_graph_nav_observation (build \<Sigma> M S))
        (graph_scan_observation (build \<Sigma> M S))
        (realize_query q)
        (cypher_graph_context_ids (build \<Sigma> M S) (realize_query q))"
    using realized_result_ids_are_selected_ids[OF
      compile_success_return_id_key[OF assms(2)]] .
  show ?thesis using F EQ ID by auto
qed


context adequate_observations
begin

theorem validation_preserved:
  assumes COMPILE: "compile_cypher \<Sigma> M I = Some cq"
      and CONTEXT: "graph_context = source_context"
  shows
    "cypher_violations graph_attr
       (\<lambda>i n. graph_nav i (query_nav_of_cy n)) graph_scan cq graph_context =
     ocl_source_violations M source_attr source_nav source_scan I source_context"
proof -
  obtain q where Q: "compile_invariant \<Sigma> M I = Some q"
      and CQ: "cq = realize_query q"
    using COMPILE unfolding compile_cypher_def by (auto split: option.splits)
  have AGREEMENT:
    "{i \<in> graph_context.
       eval_query graph_attr graph_nav graph_scan i [] (query_predicate q)
         \<noteq> SBool True} =
     ocl_source_violations M source_attr source_nav source_scan I source_context"
    using compile_preserves_direct_violations[OF Q CONTEXT]
    unfolding query_violations_def .
  show ?thesis
    using AGREEMENT by (simp add: CQ realize_query_preserves_violations)
qed

lemmas compile_cypher_preserves_direct_violations = validation_preserved

end

section \<open>Direct Cypher evaluator checks\<close>

lemma eval_cy_expr_let_shadowing:
  "eval_cy_expr A N X s []
     (CyLet ''x'' (CyInt 3) (CyLet ''x'' (CyInt 5) (CyVar ''x''))) = SInt 5"
  by simp

lemma eval_cy_expr_exists_undefined_predicate_is_false:
  "eval_cy_expr A N X s
     [(''xs'', SCollection [SUndefined, SBool False])]
     (CyExists3 (CyVar ''xs'') ''x'' (CyVar ''x'')) = SBool False"
  by simp

lemma realized_query_selects_undefined:
  assumes "i \<in> context"
      and "eval_query A N X i [] (query_predicate q) = SUndefined"
  shows "i \<in> cypher_violations A (\<lambda>j n. N j (query_nav_of_cy n)) X
                   (realize_query q) context"
  using assms by (simp add: realize_query_preserves_violations)


end
