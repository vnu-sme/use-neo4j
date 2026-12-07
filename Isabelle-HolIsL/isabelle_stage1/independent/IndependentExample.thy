theory IndependentExample
  imports IndependentSource UML_OCL_Graph_Verification.Example
begin

section \<open>The paper example under the snapshot-native source semantics\<close>

text \<open>
  The expected violations of manager_salary_dominates are computed here
  directly from example_snapshot (objects, slots and links), without Sigma
  and without the builder.  The branch oneBranch employs Alice (salary 50)
  and Bob (salary 70) and is managed by Alice; Bob is not the manager and
  earns more than the manager, so oneBranch violates the invariant.  The
  main theorem then transfers this to the generated Cypher query.
\<close>

subsection \<open>Resolved references of the invariant body\<close>

lemma example_employee_ref[simp]:
  "resolved_navigation example_model ''Branch'' ''employee'' =
     \<lparr>nav_assoc_key = ''employment'', nav_role_key = ''employee'',
       nav_source_class = ''Branch'', nav_target_class = ''Employee'',
       nav_target_mult = \<lparr>mult_lower = 0, mult_upper = Unlimited\<rparr>,
       nav_target_unique = True, nav_target_ordered = False,
       nav_direction = LeftToRight\<rparr>"
  by (simp add: resolved_navigation_def employee_association_def)

lemma example_manager_ref[simp]:
  "resolved_navigation example_model ''Branch'' ''manager'' =
     \<lparr>nav_assoc_key = ''management'', nav_role_key = ''manager'',
       nav_source_class = ''Branch'', nav_target_class = ''Employee'',
       nav_target_mult = \<lparr>mult_lower = 0, mult_upper = Finite 1\<rparr>,
       nav_target_unique = True, nav_target_ordered = False,
       nav_direction = LeftToRight\<rparr>"
  by (simp add: resolved_navigation_def manager_association_def)

lemma example_salary_resolves[simp]:
  "attribute_resolves example_model ''Employee'' ''salary''"
  "attr_key_of (resolved_attribute example_model ''Employee'' ''salary'') =
     (''Employee'', ''salary'')"
  by (simp_all add: attribute_resolves_def resolved_attribute_def
      salary_attribute_def attr_key_of_def)

lemma example_navigations_resolve[simp]:
  "navigation_resolves example_model ''Branch'' ''employee''"
  "navigation_resolves example_model ''Branch'' ''manager''"
  by (simp_all add: navigation_resolves_def)


subsection \<open>Native observations on the example snapshot\<close>

lemma ids_as_values_singleton:
  "ids_as_values {a} = [SObject a]"
proof -
  have W: "set (SOME xs. set xs = {a} \<and> distinct xs) = {a} \<and>
           distinct (SOME xs. set xs = {a} \<and> distinct xs)"
    using ids_as_values_witness[of "{a}"] by simp
  have "(SOME xs. set xs = {a} \<and> distinct xs) = [a]"
  proof (cases "SOME xs. set xs = {a} \<and> distinct xs")
    case Nil then show ?thesis using W by simp
  next
    case (Cons y ys)
    then have "y = a" "set ys \<subseteq> {a}" "a \<notin> set ys" using W by auto
    then have "ys = []" by (cases ys) auto
    then show ?thesis using Cons \<open>y = a\<close> by simp
  qed
  then show ?thesis unfolding ids_as_values_def by simp
qed

text \<open>Filtering a finite set literal element by element (keeps the
  link computations below cheap).\<close>

lemma filter_insert_eq:
  "{x \<in> insert a A. P x} = (if P a then insert a {x \<in> A. P x} else {x \<in> A. P x})"
  by auto

lemma example_native_instances_branch:
  "native_instances example_model example_snapshot ''Branch'' = {''oneBranch''}"
proof -
  have "{ob \<in> snap_objects example_snapshot.
           subclass_of example_model (obj_class ob) ''Branch''} = {branch_object}"
    by (auto simp: example_snapshot_def branch_object_def alice_object_def
        bob_object_def subclass_of_def)
  then show ?thesis by (simp add: native_instances_def branch_object_def)
qed

lemma example_native_employees:
  "native_nav example_snapshot ''oneBranch''
     (resolved_navigation example_model ''Branch'' ''employee'') CKSet =
   ids_as_values {''Alice'', ''Bob''}"
proof -
  have "native_nav_links example_snapshot ''oneBranch''
          (resolved_navigation example_model ''Branch'' ''employee'') =
        {employee_alice, employee_bob}"
    unfolding native_nav_links_def example_snapshot_def
    by (simp only: snapshot.select_convs filter_insert_eq)
       (simp add: nav_near_def employee_alice_def employee_bob_def manager_alice_def)
  then show ?thesis
    by (simp add: native_nav_def native_nav_ids_def nav_far_def
        employee_alice_def employee_bob_def)
qed

lemma example_native_manager:
  "native_nav example_snapshot ''oneBranch''
     (resolved_navigation example_model ''Branch'' ''manager'') CKSet =
   [SObject ''Alice'']"
proof -
  have "native_nav_links example_snapshot ''oneBranch''
          (resolved_navigation example_model ''Branch'' ''manager'') =
        {manager_alice}"
    unfolding native_nav_links_def example_snapshot_def
    by (simp only: snapshot.select_convs filter_insert_eq)
       (simp add: nav_near_def employee_alice_def employee_bob_def manager_alice_def)
  then show ?thesis
    by (simp add: native_nav_def native_nav_ids_def nav_far_def
        manager_alice_def ids_as_values_singleton)
qed

lemma example_native_salaries:
  "native_attr example_model example_snapshot ''Alice'' (''Employee'', ''salary'') = SInt 50"
  "native_attr example_model example_snapshot ''Bob'' (''Employee'', ''salary'') = SInt 70"
proof -
  have APP: "attr_applicable_at example_model example_snapshot ''Alice'' (''Employee'', ''salary'')"
            "attr_applicable_at example_model example_snapshot ''Bob'' (''Employee'', ''salary'')"
    by (auto simp: attr_applicable_at_def example_snapshot_def example_model_def
        alice_object_def bob_object_def salary_attribute_def attr_key_of_def
        applicable_attribute_def subclass_of_def)
  have "the_slot example_snapshot ''Alice'' (''Employee'', ''salary'') = alice_salary"
    by (rule the_slot_unique[OF example_snapshot_conforms])
       (simp_all add: example_snapshot_def alice_salary_def)
  then show "native_attr example_model example_snapshot ''Alice'' (''Employee'', ''salary'') = SInt 50"
    using APP(1) by (simp add: native_attr_def alice_salary_def)
  have "the_slot example_snapshot ''Bob'' (''Employee'', ''salary'') = bob_salary"
    by (rule the_slot_unique[OF example_snapshot_conforms])
       (simp_all add: example_snapshot_def bob_salary_def)
  then show "native_attr example_model example_snapshot ''Bob'' (''Employee'', ''salary'') = SInt 70"
    using APP(2) by (simp add: native_attr_def bob_salary_def)
qed


subsection \<open>Native evaluation of the invariant\<close>

lemma example_native_body_value:
  "eval_ocl example_model ''Branch'' []
     (native_attr example_model example_snapshot)
     (native_nav example_snapshot)
     (native_scan example_model example_snapshot)
     ''oneBranch'' [] (inv_body manager_salary_dominates) = SBool False"
proof -
  have SET: "set (ids_as_values {''Alice'', ''Bob''}) = {SObject ''Alice'', SObject ''Bob''}"
    by (simp add: ids_as_values_set)
  show ?thesis
    using example_native_employees example_native_manager
    by (simp add: manager_salary_dominates_def ocl_eval_collection_def
        use_forall_observation_contract SET example_native_salaries
        sem_equal_def sem_compare_def sem_num_compare_def)
qed

lemma example_invariant_context:
  "inv_context manager_salary_dominates = ''Branch''"
  by (simp add: manager_salary_dominates_def)

theorem example_native_violations:
  "native_ocl_violations example_model example_snapshot manager_salary_dominates =
   {''oneBranch''}"
  unfolding native_ocl_violations_def example_invariant_context
    example_native_instances_branch
  using example_native_body_value by auto


subsection \<open>Transfer to the generated Cypher query\<close>

lemma example_cypher_compiles:
  "\<exists>cq. compile_cypher example_sigma example_model manager_salary_dominates = Some cq"
  using example_compiler_succeeds unfolding compile_cypher_def by auto

theorem example_cypher_returns_native_violations:
  assumes "compile_cypher example_sigma example_model manager_salary_dominates = Some cq"
  shows "cypher_result_ids (build example_sigma example_model example_snapshot) cq =
         {''oneBranch''}"
  using ocl_cypher_correct_independent[OF example_build_admissible assms]
        example_native_violations
  by simp

text \<open>Non-vacuity in one statement: the invariant compiles, and the compiled
  Cypher query returns exactly the violation set computed from the snapshot.\<close>

theorem example_cypher_compiles_and_returns_native_violations:
  "\<exists>cq. compile_cypher example_sigma example_model manager_salary_dominates = Some cq \<and>
        cypher_result_ids (build example_sigma example_model example_snapshot) cq =
          {''oneBranch''}"
  using example_cypher_compiles example_cypher_returns_native_violations by blast

end
