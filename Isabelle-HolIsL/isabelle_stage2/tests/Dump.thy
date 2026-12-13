theory Dump
  imports UnitTests States
begin

section \<open>Export of the test cases\<close>

text \<open>
  Everything the test runner needs, computed by the verified definitions:
  the query of every invariant (@{const compile}), the graph of every state
  (@{const build}), and the expected violations (@{const violations_list},
  i.e. the OCL semantics on the object diagram).  Each part is written to
  \<open>part_<name>.json\<close> next to this theory; \<open>run_neo4j.py\<close> reads them.  By @{thm query_correct}
  and @{thm build_represents}, the formal Cypher semantics of each query on
  each graph is exactly the expected set of violations.
\<close>

definition sigmas :: "(string \<times> rep_spec) list" where
  "sigmas = [(''S1'', \<Sigma>1), (''S2'', \<Sigma>2)]"

definition bad_invs :: "unit \<Rightarrow> String.literal list" where
  "bad_invs u = map (String.implode \<circ> inv_name) (filter (\<lambda>I. \<not> inv_wf Mt I) invs)"

definition bad_states :: "unit \<Rightarrow> String.literal list" where
  "bad_states u = map (String.implode \<circ> fst)
     (filter (\<lambda>(n, objs, sl, lks). \<not> conf_check Mt objs sl lks) state_data)"

lemma sigmas_wf: "\<forall>(n, \<Sigma>)\<in>set sigmas. rep_wf \<Sigma> Mt"
  using \<Sigma>1_wf \<Sigma>2_wf by (simp add: sigmas_def)

definition queries_json :: "unit \<Rightarrow> string" where
  "queries_json u = jarr (concat (map (\<lambda>(sn, \<Sigma>). map (\<lambda>I.
         jobj [(''sigma'', jstr sn), (''inv'', jstr (inv_name I)), (''ctx'', jstr (inv_ctx I)),
               (''query'', case compile \<Sigma> Mt I of None \<Rightarrow> ''null'' | Some q \<Rightarrow> jstr (query_str q))]) invs) sigmas))"

definition graphs_json :: "unit \<Rightarrow> string" where
  "graphs_json u = jarr (concat (map (\<lambda>(sn, \<Sigma>). map (\<lambda>(stn, \<sigma>).
         jobj [(''sigma'', jstr sn), (''state'', jstr stn),
               (''create'', jstr (graph_str \<Sigma> Mt (build \<Sigma> Mt \<sigma>)))]) states) sigmas))"

definition expect_json :: "unit \<Rightarrow> string" where
  "expect_json u = jarr (concat (map (\<lambda>(stn, \<sigma>). map (\<lambda>I.
         jobj [(''state'', jstr stn), (''inv'', jstr (inv_name I)),
               (''viol'', jarr (map jstr (violations_list Mt \<sigma> I)))]) invs) states))"

definition lit :: "string \<Rightarrow> String.literal" where "lit = String.implode"

definition unit_json_u :: "unit \<Rightarrow> string" where "unit_json_u u = unit_json"

definition example_json :: "unit \<Rightarrow> string" where
  "example_json u = jobj [
     (''create'', jstr (graph_str \<Sigma>0 M0 (build \<Sigma>0 M0 \<sigma>0))),
     (''invs'', jarr (map (\<lambda>I. jobj [(''inv'', jstr (inv_name I)),
         (''query'', case compile \<Sigma>0 M0 I of None \<Rightarrow> ''null'' | Some q \<Rightarrow> jstr (query_str q)),
         (''viol'', jarr (map jstr (violations_list M0 \<sigma>0 I)))]) [I1, I2, I3, I4]))]"

ML \<open>
structure Dump_Out =
struct
  val dir = Resources.master_directory @{theory}
  fun step name f =
    let val (t, r) = Timing.timing f ()
    in
      File.write (Path.append dir (Path.basic ("part_" ^ name ^ ".json"))) r;
      writeln ("part_" ^ name ^ ".json: " ^ string_of_int (size r) ^ " bytes, " ^ Timing.message t)
    end
  fun check name bs = if null bs then "[]" else error (name ^ ": " ^ commas bs)
end
\<close>

ML \<open> Dump_Out.step "bad_invs" (fn () => Dump_Out.check "ill-typed invariants" (@{code bad_invs} ())) \<close>
ML \<open> Dump_Out.step "example" (fn () => @{code lit} (@{code example_json} ())) \<close>
ML \<open> Dump_Out.step "queries" (fn () => @{code lit} (@{code queries_json} ())) \<close>
ML \<open> Dump_Out.step "unit" (fn () => @{code lit} (@{code unit_json_u} ())) \<close>
ML \<open> Dump_Out.step "graphs" (fn () => @{code lit} (@{code graphs_json} ())) \<close>
ML \<open> Dump_Out.step "bad_states" (fn () => Dump_Out.check "non-conforming states" (@{code bad_states} ())) \<close>
ML \<open> Dump_Out.step "expect" (fn () => @{code lit} (@{code expect_json} ())) \<close>

end
