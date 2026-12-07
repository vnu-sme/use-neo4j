theory Example
  imports Adequacy
begin

section \<open>Executable paper example\<close>

text \<open>
  This theory instantiates the Branch--Employee example from the paper.  It is
  deliberately part of the session: the equations below are executable
  regression checks, while the lemmas are checked by Isabelle/HOL.
\<close>

definition branch_class :: class_decl where
  "branch_class =
     \<lparr>cls_name = ''Branch'', cls_abstract = False\<rparr>"

definition employee_class :: class_decl where
  "employee_class =
     \<lparr>cls_name = ''Employee'', cls_abstract = False\<rparr>"

definition salary_attribute :: attribute_decl where
  "salary_attribute =
     \<lparr>attr_owner = ''Employee'',
       attr_name = ''salary'',
       attr_type = Primitive TInteger,
       attr_mult = \<lparr>mult_lower = 1, mult_upper = Finite 1\<rparr>\<rparr>"

definition employee_association :: association_decl where
  "employee_association =
     \<lparr>assoc_key = ''employment'',
       assoc_left =
         \<lparr>end_class = ''Branch'', end_role = ''branch'',
           end_mult = \<lparr>mult_lower = 0, mult_upper = Unlimited\<rparr>,
           end_ordered = False, end_unique = True\<rparr>,
       assoc_right =
         \<lparr>end_class = ''Employee'', end_role = ''employee'',
           end_mult = \<lparr>mult_lower = 0, mult_upper = Unlimited\<rparr>,
           end_ordered = False, end_unique = True\<rparr>\<rparr>"

definition manager_association :: association_decl where
  "manager_association =
     \<lparr>assoc_key = ''management'',
       assoc_left =
         \<lparr>end_class = ''Branch'', end_role = ''managedBranch'',
           end_mult = \<lparr>mult_lower = 0, mult_upper = Finite 1\<rparr>,
           end_ordered = False, end_unique = True\<rparr>,
       assoc_right =
         \<lparr>end_class = ''Employee'', end_role = ''manager'',
           end_mult = \<lparr>mult_lower = 0, mult_upper = Finite 1\<rparr>,
           end_ordered = False, end_unique = True\<rparr>\<rparr>"

definition manager_salary_dominates :: ocl_invariant where
  "manager_salary_dominates =
     \<lparr>inv_key = ''ManagerSalaryDominates'',
       inv_context = ''Branch'',
       inv_body =
         OForAll (ONav OSelf ''employee'') ''e''
           (OBinary BImplies
             (OBinary BNeq (OVar ''e'') (ONav OSelf ''manager''))
             (OBinary BGt
               (OAttr (ONav OSelf ''manager'') ''salary'')
               (OAttr (OVar ''e'') ''salary'')))\<rparr>"

definition example_model :: ocl_model where
  "example_model =
     \<lparr>model_classes = {branch_class, employee_class},
       model_attributes = {salary_attribute},
       model_associations = {employee_association, manager_association},
       model_generalizations = {},
       model_invariants = {manager_salary_dominates}\<rparr>"

definition example_sigma :: rep_spec where
  "example_sigma =
     \<lparr>sigma_id_key = ''id'',
       sigma_class_label = (\<lambda>c. c),
       sigma_attr_key = (\<lambda>ak. snd ak),
       sigma_assoc_type =
         (\<lambda>a. if a = ''employment'' then ''EMPLOYEE'' else ''MANAGER''),
       sigma_assoc_direction =
         (\<lambda>a. if a = ''employment'' then Reverse else Forward)\<rparr>"

definition branch_object :: object_instance where
  "branch_object = \<lparr>obj_id = ''oneBranch'', obj_class = ''Branch''\<rparr>"

definition alice_object :: object_instance where
  "alice_object = \<lparr>obj_id = ''Alice'', obj_class = ''Employee''\<rparr>"

definition bob_object :: object_instance where
  "bob_object = \<lparr>obj_id = ''Bob'', obj_class = ''Employee''\<rparr>"

definition alice_salary :: slot_instance where
  "alice_salary =
     \<lparr>slot_object = ''Alice'', slot_attr = (''Employee'', ''salary''),
       slot_values = [VInt 50]\<rparr>"

definition bob_salary :: slot_instance where
  "bob_salary =
     \<lparr>slot_object = ''Bob'', slot_attr = (''Employee'', ''salary''),
       slot_values = [VInt 70]\<rparr>"

definition employee_alice :: link_instance where
  "employee_alice =
     \<lparr>link_id = ''employmentAlice'',
       link_assoc = ''employment'', link_left = ''oneBranch'',
       link_right = ''Alice''\<rparr>"

definition employee_bob :: link_instance where
  "employee_bob =
     \<lparr>link_id = ''employmentBob'',
       link_assoc = ''employment'', link_left = ''oneBranch'',
       link_right = ''Bob''\<rparr>"

definition manager_alice :: link_instance where
  "manager_alice =
     \<lparr>link_id = ''managementAlice'',
       link_assoc = ''management'', link_left = ''oneBranch'',
       link_right = ''Alice''\<rparr>"

definition example_snapshot :: snapshot where
  "example_snapshot =
     \<lparr>snap_objects = {branch_object, alice_object, bob_object},
       snap_slots = {alice_salary, bob_salary},
       snap_links = {employee_alice, employee_bob, manager_alice}\<rparr>"


section \<open>Checked transformation results\<close>

lemma example_class_names[simp]:
  "class_names example_model = {''Branch'', ''Employee''}"
  by (simp add: class_names_def example_model_def branch_class_def
      employee_class_def)

lemma example_assoc_names[simp]:
  "assoc_names example_model = {''employment'', ''management''}"
  by (simp add: assoc_names_def example_model_def employee_association_def
      manager_association_def)

lemma example_parent_rel[simp]:
  "parent_rel example_model = {}"
  by (auto simp: parent_rel_def example_model_def)

lemma example_invariants[simp]:
  "model_invariants example_model = {manager_salary_dominates}"
  by (simp add: example_model_def)

lemma example_employee_navigation_candidates[simp]:
  "navigation_candidates example_model ''Branch'' ''employee'' =
     {(employee_association, LeftToRight)}"
  by (auto simp: navigation_candidates_def example_model_def
      employee_association_def manager_association_def subclass_of_def)

lemma example_manager_navigation_candidates[simp]:
  "navigation_candidates example_model ''Branch'' ''manager'' =
     {(manager_association, LeftToRight)}"
  by (auto simp: navigation_candidates_def example_model_def
      employee_association_def manager_association_def subclass_of_def)

lemma example_salary_attribute_candidates[simp]:
  "matching_attributes example_model ''Employee'' ''salary'' =
     {salary_attribute}"
  by (auto simp: matching_attributes_def example_model_def salary_attribute_def
      applicable_attribute_def subclass_of_def)

lemma example_class_model_conforms:
  "model_conforms MM_Class example_model"
  by (auto simp add: model_conforms_def example_model_def branch_class_def
      employee_class_def salary_attribute_def employee_association_def
      manager_association_def manager_salary_dominates_def attr_key_of_def
      type_defined_def wf_multiplicity_def unique_by_def MM_Class_def
      class_names_def parent_rel_def acyclic_def)

lemma example_invariant_well_typed:
  "invariant_wf example_model manager_salary_dominates"
  by (simp add: invariant_wf_def manager_salary_dominates_def
      navigation_resolves_def resolved_navigation_def attribute_resolves_def
      resolved_attribute_def employee_association_def manager_association_def
      salary_attribute_def comparable_operands_def numeric_operands_def)

lemma example_model_admissible:
  "ocl_model_conforms example_model"
  using example_class_model_conforms example_invariant_well_typed
  by (simp add: ocl_model_conforms_def example_model_def)

lemma example_representation_well_formed:
  "rep_spec_wf example_sigma example_model"
  by (simp add: rep_spec_wf_def example_sigma_def example_model_def
      branch_class_def employee_class_def salary_attribute_def
      employee_association_def manager_association_def
      class_names_def assoc_names_def attr_key_of_def
      valid_graph_name_def inj_on_def)

lemma example_builder_supported:
  "builder_supported_model example_model"
  by (simp add: builder_supported_model_def primitive_scalar_attribute_def
      example_model_def salary_attribute_def)

lemma example_management_left_links:
  "{l\<in>snap_links example_snapshot.
      link_assoc l = ''management'' \<and> link_left l = ''oneBranch''} = {manager_alice}"
  by (auto simp: example_snapshot_def employee_alice_def employee_bob_def
      manager_alice_def)

lemma example_management_alice_links:
  "{l\<in>snap_links example_snapshot.
      link_assoc l = ''management'' \<and> link_right l = ''Alice''} = {manager_alice}"
  by (auto simp: example_snapshot_def employee_alice_def employee_bob_def
      manager_alice_def)

lemma example_management_bob_links:
  "{l\<in>snap_links example_snapshot.
      link_assoc l = ''management'' \<and> link_right l = ''Bob''} = {}"
  by (auto simp: example_snapshot_def employee_alice_def employee_bob_def
      manager_alice_def)

lemma example_management_counts:
  "count_right_targets example_snapshot manager_association ''oneBranch'' = 1"
  "count_left_sources example_snapshot manager_association ''Alice'' = 1"
  "count_left_sources example_snapshot manager_association ''Bob'' = 0"
  by (simp_all add: count_right_targets_def count_left_sources_def
      manager_association_def example_management_left_links
      example_management_alice_links example_management_bob_links)

lemma example_association_multiplicities:
  "association_multiplicities_hold example_model example_snapshot"
  using example_management_counts
  by (auto simp: association_multiplicities_hold_def example_model_def
      example_snapshot_def branch_object_def alice_object_def bob_object_def
      employee_association_def manager_association_def subclass_of_def
      parent_rel_def multiplicity_holds_def)

lemma example_snapshot_finite:
  "finite (snap_objects example_snapshot)"
  "finite (snap_slots example_snapshot)"
  "finite (snap_links example_snapshot)"
  by (simp_all add: example_snapshot_def)

lemma example_object_ids_unique:
  "unique_by obj_id (snap_objects example_snapshot)"
  by (simp add: unique_by_def example_snapshot_def branch_object_def
      alice_object_def bob_object_def)

lemma example_link_ids_unique:
  "unique_by link_id (snap_links example_snapshot)"
  by (simp add: unique_by_def example_snapshot_def employee_alice_def
      employee_bob_def manager_alice_def)

lemma example_objects_well_formed:
  "\<forall>ob\<in>snap_objects example_snapshot.
      obj_class ob \<in> class_names example_model \<and>
      \<not> is_abstract_class example_model (obj_class ob)"
  by (auto simp: example_snapshot_def example_model_def branch_object_def
      alice_object_def bob_object_def branch_class_def employee_class_def
      class_names_def is_abstract_class_def)

lemma example_slots_unique:
  "unique_by slot_key_of (snap_slots example_snapshot)"
  by (simp add: unique_by_def example_snapshot_def alice_salary_def
      bob_salary_def slot_key_of_def)

lemma example_slots_well_formed:
  "\<forall>sl\<in>snap_slots example_snapshot. slot_wf example_model example_snapshot sl"
  by (auto simp: slot_wf_def example_model_def example_snapshot_def
      alice_salary_def bob_salary_def alice_object_def bob_object_def
      salary_attribute_def attr_key_of_def applicable_attribute_def
      subclass_of_def parent_rel_def multiplicity_holds_def)

lemma example_required_slots:
  "all_required_slots_present example_model example_snapshot"
proof -
  have ALICE:
    "\<exists>!sl. sl\<in>snap_slots example_snapshot \<and>
       slot_object sl = ''Alice'' \<and>
       slot_attr sl = (''Employee'', ''salary'')"
  proof (rule ex1I[of _ alice_salary])
    show "alice_salary \<in> snap_slots example_snapshot \<and>
          slot_object alice_salary = ''Alice'' \<and>
          slot_attr alice_salary = (''Employee'', ''salary'')"
      by (simp add: example_snapshot_def alice_salary_def)
  next
    fix sl
    assume "sl \<in> snap_slots example_snapshot \<and>
            slot_object sl = ''Alice'' \<and>
            slot_attr sl = (''Employee'', ''salary'')"
    then show "sl = alice_salary"
      by (auto simp: example_snapshot_def bob_salary_def)
  qed
  have BOB:
    "\<exists>!sl. sl\<in>snap_slots example_snapshot \<and>
       slot_object sl = ''Bob'' \<and>
       slot_attr sl = (''Employee'', ''salary'')"
  proof (rule ex1I[of _ bob_salary])
    show "bob_salary \<in> snap_slots example_snapshot \<and>
          slot_object bob_salary = ''Bob'' \<and>
          slot_attr bob_salary = (''Employee'', ''salary'')"
      by (simp add: example_snapshot_def bob_salary_def)
  next
    fix sl
    assume "sl \<in> snap_slots example_snapshot \<and>
            slot_object sl = ''Bob'' \<and>
            slot_attr sl = (''Employee'', ''salary'')"
    then show "sl = bob_salary"
      by (auto simp: example_snapshot_def alice_salary_def)
  qed
  show ?thesis
    using ALICE BOB
    by (auto simp: all_required_slots_present_def example_model_def
        example_snapshot_def branch_object_def alice_object_def bob_object_def
        salary_attribute_def attr_key_of_def applicable_attribute_def
        subclass_of_def parent_rel_def)
qed

lemma example_links_well_formed:
  "\<forall>l\<in>snap_links example_snapshot. link_wf example_model example_snapshot l"
  by (auto simp: link_wf_def example_model_def example_snapshot_def
      employee_association_def manager_association_def
      employee_alice_def employee_bob_def manager_alice_def
      branch_object_def alice_object_def bob_object_def
      subclass_of_def parent_rel_def)

lemma example_unique_ends:
  "association_unique_ends_hold example_model example_snapshot"
  by (auto simp: association_unique_ends_hold_def unique_by_def
      example_model_def example_snapshot_def employee_association_def
      manager_association_def employee_alice_def employee_bob_def
      manager_alice_def)

lemma example_snapshot_conforms:
  "snapshot_conforms example_model example_snapshot"
  using example_snapshot_finite example_object_ids_unique
    example_link_ids_unique example_objects_well_formed
    example_slots_unique example_slots_well_formed example_required_slots
    example_links_well_formed example_association_multiplicities
    example_unique_ends
  unfolding snapshot_conforms_def by blast

lemma example_build_admissible:
  "build_admissible example_sigma example_model example_snapshot"
  using example_class_model_conforms example_snapshot_conforms
    example_representation_well_formed example_builder_supported
  unfolding build_admissible_def by blast

lemma example_graph_conforms:
  "graph_conforms MM_Graph
     (build example_sigma example_model example_snapshot)"
  using build_graph_conforms example_build_admissible
  by blast

lemma example_generated_nodes:
  "pg_nodes (build example_sigma example_model example_snapshot) =
     {''oneBranch'', ''Alice'', ''Bob''}"
  by (simp add: example_snapshot_def branch_object_def alice_object_def
      bob_object_def object_ids_def)

lemma employee_navigation_reverses_physical_edge:
  "physical_traversal
     (sigma_assoc_direction example_sigma ''employment'')
     LeftToRight = TraverseIn"
  by (simp add: example_sigma_def)

lemma manager_navigation_follows_physical_edge:
  "physical_traversal
     (sigma_assoc_direction example_sigma ''management'')
     LeftToRight = TraverseOut"
  by (simp add: example_sigma_def)

lemma example_employee_edge_is_physically_reversed:
  "pg_source (build example_sigma example_model example_snapshot) employee_bob = ''Bob'' \<and>
   pg_target (build example_sigma example_model example_snapshot) employee_bob = ''oneBranch''"
  by (simp add: build_source_def build_target_def example_sigma_def
      employee_bob_def)

lemma example_object_node_bijection:
  "bij_betw obj_id
     (snap_objects example_snapshot)
     (pg_nodes (build example_sigma example_model example_snapshot))"
  using build_object_node_bijection example_snapshot_conforms by blast

lemma example_compiler_succeeds:
  "\<exists>q. compile_invariant example_sigma example_model
          manager_salary_dominates = Some q"
  using compile_total_on_admitted_invariant[
      OF example_model_admissible
         example_representation_well_formed
         example_builder_supported]
  unfolding example_model_def by simp

lemma example_compiled_query_contract:
  assumes "compile_cypher example_sigma example_model
             manager_salary_dominates = Some cq"
  shows "cy_context_label cq = ''Branch'' \<and>
         cy_return_id_key cq = ''id'' \<and>
         cy_keep_non_true cq \<and>
         cy_return_distinct cq"
  using compile_cypher_context[OF assms]
        compile_cypher_return_id[OF assms]
        compile_cypher_violation_wrapper[OF assms]
  unfolding example_sigma_def manager_salary_dominates_def by simp

section \<open>Repeated links at a non-unique association end\<close>

definition repeated_employment_association :: association_decl where
  "repeated_employment_association =
     \<lparr>assoc_key = ''employment'',
       assoc_left =
         \<lparr>end_class = ''Branch'', end_role = ''branch'',
           end_mult = \<lparr>mult_lower = 0, mult_upper = Unlimited\<rparr>,
           end_ordered = False, end_unique = False\<rparr>,
       assoc_right =
         \<lparr>end_class = ''Employee'', end_role = ''employee'',
           end_mult = \<lparr>mult_lower = 0, mult_upper = Unlimited\<rparr>,
           end_ordered = False, end_unique = False\<rparr>\<rparr>"

definition repeated_model :: ocl_model where
  "repeated_model =
     \<lparr>model_classes = {branch_class, employee_class},
       model_attributes = {},
       model_associations = {repeated_employment_association},
       model_generalizations = {}, model_invariants = {}\<rparr>"

definition repeated_link_one :: link_instance where
  "repeated_link_one =
     \<lparr>link_id = ''employmentAliceOne'', link_assoc = ''employment'',
       link_left = ''oneBranch'', link_right = ''Alice''\<rparr>"

definition repeated_link_two :: link_instance where
  "repeated_link_two =
     \<lparr>link_id = ''employmentAliceTwo'', link_assoc = ''employment'',
       link_left = ''oneBranch'', link_right = ''Alice''\<rparr>"

definition repeated_snapshot :: snapshot where
  "repeated_snapshot =
     \<lparr>snap_objects = {branch_object, alice_object},
       snap_slots = {}, snap_links = {repeated_link_one, repeated_link_two}\<rparr>"

lemma repeated_snapshot_conforms:
  "snapshot_conforms repeated_model repeated_snapshot"
  by (auto simp: snapshot_conforms_def repeated_model_def repeated_snapshot_def
      repeated_employment_association_def repeated_link_one_def
      repeated_link_two_def branch_class_def employee_class_def
      branch_object_def alice_object_def class_names_def unique_by_def
      is_abstract_class_def subclass_of_def parent_rel_def
      all_required_slots_present_def association_multiplicities_hold_def
      association_unique_ends_hold_def multiplicity_holds_def link_wf_def)

lemma repeated_navigation_candidates[simp]:
  "navigation_candidates repeated_model ''Branch'' ''employee'' =
   {(repeated_employment_association, LeftToRight)}"
  by (auto simp: navigation_candidates_def repeated_model_def
      repeated_employment_association_def branch_class_def employee_class_def
      subclass_of_def parent_rel_def)

lemma repeated_class_names[simp]:
  "class_names repeated_model = {''Branch'', ''Employee''}"
  by (simp add: class_names_def repeated_model_def branch_class_def employee_class_def)

lemma repeated_navigation_ref[simp]:
  "resolved_navigation repeated_model ''Branch'' ''employee'' =
     \<lparr>nav_assoc_key = ''employment'', nav_role_key = ''employee'',
       nav_source_class = ''Branch'', nav_target_class = ''Employee'',
       nav_target_mult = \<lparr>mult_lower = 0, mult_upper = Unlimited\<rparr>,
       nav_target_unique = False, nav_target_ordered = False,
       nav_direction = LeftToRight\<rparr>"
  by (simp add: resolved_navigation_def repeated_employment_association_def)

lemma repeated_navigation_is_bag:
  "infer_type repeated_model ''Branch'' [] (ONav OSelf ''employee'') =
   Some (OTBag (OTObject ''Employee''))"
  by (simp add: repeated_employment_association_def
      navigation_resolves_def resolved_navigation_def)

lemma repeated_navigation_counts:
  "length (snapshot_nav_observation example_sigma repeated_snapshot
       ''oneBranch'' (resolved_navigation repeated_model ''Branch'' ''employee'') CKBag) = 2"
  "length (snapshot_nav_observation example_sigma repeated_snapshot
       ''oneBranch'' (resolved_navigation repeated_model ''Branch'' ''employee'') CKSet) = 1"
proof -
  have FIN: "finite (snap_links repeated_snapshot)"
    by (simp add: repeated_snapshot_def)
  have BAG: "snapshot_nav_links example_sigma repeated_snapshot
       ''oneBranch'' (resolved_navigation repeated_model ''Branch'' ''employee'') =
       {repeated_link_one, repeated_link_two}"
    by (auto simp: snapshot_nav_links_def repeated_snapshot_def example_sigma_def
        repeated_link_one_def repeated_link_two_def
        build_target_def build_source_def)
  have SET: "snapshot_nav_ids example_sigma repeated_snapshot
       ''oneBranch'' (resolved_navigation repeated_model ''Branch'' ''employee'') =
       {''Alice''}"
    using BAG
    by (simp add: snapshot_nav_ids_from_links snapshot_nav_endpoint_def
        example_sigma_def repeated_link_one_def repeated_link_two_def
        build_target_def build_source_def)
  show "length (snapshot_nav_observation example_sigma repeated_snapshot
       ''oneBranch'' (resolved_navigation repeated_model ''Branch'' ''employee'') CKBag) = 2"
    using snapshot_bag_nav_cardinality[OF FIN] BAG
    by (simp add: repeated_link_one_def repeated_link_two_def)
  show "length (snapshot_nav_observation example_sigma repeated_snapshot
       ''oneBranch'' (resolved_navigation repeated_model ''Branch'' ''employee'') CKSet) = 1"
    using snapshot_set_nav_cardinality[OF FIN] SET by simp
qed

value "build_nodes example_snapshot"
value "(build_source example_sigma employee_bob,
        build_target example_sigma employee_bob)"
value "physical_traversal
         (sigma_assoc_direction example_sigma ''employment'') LeftToRight"

end
