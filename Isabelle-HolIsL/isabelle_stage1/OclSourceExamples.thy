theory OclSourceExamples
  imports OclSourceCorrectness Example
begin

section \<open>Source regressions with independently stated expected values\<close>

definition source_test_types :: type_env where
  "source_test_types = [(''xs'', OTBag OTInt), (''p'', OTBool)]"

definition source_test_values :: "sem_value list \<Rightarrow> sem_env" where
  "source_test_values xs = [(''xs'', SCollection xs), (''p'', SUndefined)]"

definition source_filtered_sum :: ocl_expr where
  "source_filtered_sum = OLet ''limit'' (OInt 0)
    (OUnary USum
      (OCollect
        (OSelect (OVar ''xs'') ''x'' (OBinary BLt (OVar ''x'') (OVar ''limit'')))
        ''x'' (OBinary BAdd (OVar ''x'') (OInt 1))))"

lemma source_filtered_sum_type:
  "infer_type M C source_test_types source_filtered_sum = Some OTInt"
  by (simp add: source_test_types_def source_filtered_sum_def)

lemma source_filtered_sum_negative_duplicates:
  "eval_ocl M C source_test_types A N X s
     (source_test_values [SInt (-2), SInt (-2), SInt 3]) source_filtered_sum = SInt (-2)"
  by (simp add: source_test_types_def source_test_values_def source_filtered_sum_def
      ocl_eval_collection_def sem_compare_def sem_num_compare_def sem_num_arith_def)

lemma source_filtered_sum_resolved_value:
  "eval_core A N X s (source_test_values [SInt (-2), SInt (-2), SInt 3])
     (resolve_expr M C source_test_types source_filtered_sum) = SInt (-2)"
  using resolve_expr_preserves_source_value[OF source_filtered_sum_type]
    source_filtered_sum_negative_duplicates by metis

lemma source_let_shadowing:
  "eval_ocl M C [] A N X s []
    (OLet ''x'' (OInt 7)
      (OBinary BAdd (OLet ''x'' (OBinary BAdd (OVar ''x'') (OInt 1)) (OVar ''x''))
        (OVar ''x''))) = SInt 15"
  by (simp add: sem_num_arith_def)

lemma source_iterator_and_let_shadowing:
  "eval_ocl M C source_test_types A N X s
    (source_test_values [SInt (-2), SInt (-2), SInt 3])
    (OLet ''x'' (OInt 10)
      (OBinary BAdd
        (OUnary USum (OCollect (OVar ''xs'') ''x''
          (OLet ''x'' (OBinary BAdd (OVar ''x'') (OInt 1)) (OVar ''x''))))
        (OVar ''x''))) = SInt 12"
  by (simp add: source_test_types_def source_test_values_def
      ocl_eval_collection_def sem_num_arith_def)

lemma source_select_undefined_predicate:
  "eval_ocl M C source_test_types A N X s (source_test_values xs)
     (OSelect (OVar ''xs'') ''x'' (OVar ''p'')) = SCollection []"
  by (induction xs) (simp_all add: source_test_types_def source_test_values_def ocl_eval_collection_def)

lemma source_reject_undefined_predicate:
  "eval_ocl M C source_test_types A N X s (source_test_values xs)
     (OReject (OVar ''xs'') ''x'' (OVar ''p'')) = SCollection xs"
  by (simp add: source_test_types_def source_test_values_def ocl_eval_collection_def sem_reject_def)

lemma source_forall_undefined_predicate:
  "eval_ocl M C source_test_types A N X s (source_test_values (v#xs))
     (OForAll (OVar ''xs'') ''x'' (OVar ''p'')) = SBool False"
  by (simp add: source_test_types_def source_test_values_def ocl_eval_collection_def)

lemma source_exists_undefined_predicate:
  "eval_ocl M C source_test_types A N X s (source_test_values xs)
     (OExists (OVar ''xs'') ''x'' (OVar ''p'')) = SBool False"
  by (induction xs) (simp_all add: source_test_types_def source_test_values_def ocl_eval_collection_def)

lemma source_empty_iterators:
  "eval_ocl M C source_test_types A N X s (source_test_values [])
     (OForAll (OVar ''xs'') ''x'' (OVar ''p'')) = SBool True"
  "eval_ocl M C source_test_types A N X s (source_test_values [])
     (OExists (OVar ''xs'') ''x'' (OVar ''p'')) = SBool False"
  by (simp_all add: source_test_types_def source_test_values_def ocl_eval_collection_def)

lemma source_whole_undefined_iterators:
  "eval_ocl M C source_test_types A N X s [(''xs'', SUndefined)]
     (OExists (OVar ''xs'') ''x'' (OBool True)) = SUndefined"
  "eval_ocl M C source_test_types A N X s [(''xs'', SUndefined)]
     (OForAll (OVar ''xs'') ''x'' (OBool True)) = SUndefined"
  by (simp_all add: source_test_types_def ocl_eval_collection_def)

lemma source_negated_exists_undefined_predicate:
  "eval_ocl M C source_test_types A N X s (source_test_values [v])
     (OUnary UNot (OExists (OVar ''xs'') ''x'' (OVar ''p''))) = SBool True"
  by (simp add: source_test_types_def source_test_values_def ocl_eval_collection_def)

lemma source_sum_empty_and_undefined:
  "eval_ocl M C source_test_types A N X s (source_test_values [])
     (OUnary USum (OCollect (OVar ''xs'') ''x'' (OVar ''x''))) = SInt 0"
  "eval_ocl M C source_test_types A N X s [(''xs'', SUndefined)]
     (OUnary USum (OCollect (OVar ''xs'') ''x'' (OVar ''x''))) = SUndefined"
  "eval_ocl M C source_test_types A N X s (source_test_values [SInt 2, SUndefined])
     (OUnary USum (OCollect (OVar ''xs'') ''x'' (OVar ''x''))) = SUndefined"
  by (simp_all add: source_test_types_def source_test_values_def ocl_eval_collection_def)

lemma source_if_undefined_guard:
  "eval_ocl M C source_test_types A N X s (source_test_values [])
     (OIf (OVar ''p'') (OInt 1) (OInt 2)) = SUndefined"
  by (simp add: source_test_types_def source_test_values_def)

lemma source_nonobject_property_rejected:
  "eval_ocl M C [(''n'', OTInt)] A N X s [(''n'', SInt 7)]
     (OAttr (OVar ''n'') a) = SUndefined"
  "infer_type M C [(''n'', OTInt)] (OAttr (OVar ''n'') a) = None"
  by simp_all

lemma source_attribute_declaration_lookup:
  "eval_ocl example_model ''Employee'' [] A N X s []
     (OAttr OSelf ''salary'') = A s (''Employee'', ''salary'')"
  by (simp add: attribute_resolves_def resolved_attribute_def salary_attribute_def attr_key_of_def)

lemma source_single_navigation_cardinality:
  "eval_ocl example_model ''Branch'' [] A (\<lambda>_ _ _. []) X s []
     (ONav OSelf ''manager'') = SUndefined"
  "eval_ocl example_model ''Branch'' [] A (\<lambda>_ _ _. [SObject i]) X s []
     (ONav OSelf ''manager'') = SObject i"
  "eval_ocl example_model ''Branch'' [] A (\<lambda>_ _ _. [SObject i, SObject j]) X s []
     (ONav OSelf ''manager'') = SUndefined"
  by (simp_all add: navigation_resolves_def resolved_navigation_def manager_association_def)

lemma source_snapshot_navigation_bag_duplicates:
  "eval_ocl repeated_model ''Branch'' [] A
     (snapshot_nav_observation example_sigma repeated_snapshot) X ''oneBranch'' []
     (OUnary USize (ONav OSelf ''employee'')) = SInt 2"
  using repeated_navigation_counts(1)
  by (simp add: navigation_resolves_def)

lemma source_all_instances:
  "eval_ocl example_model ''Branch'' [] A N X s [] (OAllInstances ''Employee'') =
    SCollection (X ''Employee'')"
  by simp

end
