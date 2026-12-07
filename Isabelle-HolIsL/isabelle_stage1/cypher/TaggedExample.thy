theory TaggedExample
  imports TaggedEndToEnd UML_OCL_Graph_Verification_Independent.IndependentExample
begin

section \<open>The Branch--Employee example through the tagged realization\<close>

text \<open>The invariant manager_salary_dominates of the running example passes
  tagged_compile, and the tagged query, run with Cypher semantics on the
  built graph, returns exactly the violating branch, for every row order.
  This shows that the hypotheses of tagged_cypher_correct can be met.\<close>

lemma example_cy_profile:
  "cy_profile example_model (inv_context manager_salary_dominates) []
     (inv_body manager_salary_dominates)"
  by (simp add: manager_salary_dominates_def)

lemma example_tagged_compiles:
  "tagged_compile example_sigma example_model manager_salary_dominates =
   Some (tagged_query example_sigma example_model manager_salary_dominates)"
  using example_cypher_compiles example_cy_profile by (auto simp: tagged_compile_def)

theorem example_tagged_query_result:
  assumes OM: "\<And>m. mset (\<omega> m) = m"
  shows "cx_run \<omega> (build example_sigma example_model example_snapshot)
           (tagged_query example_sigma example_model manager_salary_dominates) =
         Some {CVStr ''oneBranch''}"
  using tagged_cypher_correct[OF example_build_admissible example_tagged_compiles OM]
        example_native_violations by simp

end
