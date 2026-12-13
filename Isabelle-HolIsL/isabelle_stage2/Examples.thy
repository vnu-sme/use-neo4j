theory Examples
  imports QueryCorrectness
begin

section \<open>Examples and code export\<close>

subsection \<open>Executable list of violations\<close>

lemma is_instance_code[code]:
  "is_instance M \<sigma> ob C = (case class_of \<sigma> ob of Some c \<Rightarrow> subclass_of M c C | None \<Rightarrow> False)"
  by (auto simp: is_instance_def split: option.splits)

definition violations_list :: "uml_model \<Rightarrow> ostate \<Rightarrow> oinvariant \<Rightarrow> oid list" where
  "violations_list M \<sigma> I =
     filter (\<lambda>ob. is_instance M \<sigma> ob (inv_ctx I) \<and> oeval M \<sigma> ob Map.empty (inv_body I) \<noteq> OTrue)
            (obj_ids \<sigma>)"

lemma violations_list_set: "set (violations_list M \<sigma> I) = violations M \<sigma> I"
  by (auto simp: violations_list_def violations_def dest: is_instance_in_ids)

subsection \<open>A small model: persons, parenthood, marriage\<close>

definition person_end :: "role_name \<Rightarrow> upper \<Rightarrow> assoc_end" where
  "person_end role u = \<lparr>ae_class = ''Person'', ae_role = role, ae_lower = 0, ae_upper = u\<rparr>"

definition M0 :: uml_model where
  "M0 = \<lparr> m_classes = [\<lparr>cd_name = ''Person'', cd_abstract = False, cd_parents = []\<rparr>],
          m_attrs = [\<lparr>ad_owner = ''Person'', ad_name = ''age'', ad_type = TInteger, ad_required = True\<rparr>,
                     \<lparr>ad_owner = ''Person'', ad_name = ''name'', ad_type = TString, ad_required = False\<rparr>],
          m_assocs = [\<lparr>as_name = ''Parenthood'', as_left = person_end ''parents'' (UBound 2),
                                                  as_right = person_end ''children'' UStar\<rparr>,
                      \<lparr>as_name = ''Marriage'', as_left = person_end ''husband'' (UBound 1),
                                                as_right = person_end ''wife'' (UBound 1)\<rparr>] \<rparr>"

definition slots0 :: "((oid \<times> (cname \<times> aname)) \<times> pval) list" where
  "slots0 = [((''p1'', (''Person'', ''age'')), PInt 40), ((''p1'', (''Person'', ''name'')), PString ''Ann''),
             ((''p2'', (''Person'', ''age'')), PInt 10), ((''p2'', (''Person'', ''name'')), PString ''Bob''),
             ((''p3'', (''Person'', ''age'')), PInt 50), ((''p3'', (''Person'', ''name'')), PString ''Ann'')]"

definition \<sigma>0 :: ostate where
  "\<sigma>0 = \<lparr> st_objects = [(''p1'', ''Person''), (''p2'', ''Person''), (''p3'', ''Person'')],
          st_slots = (\<lambda>ob ak. map_of slots0 (ob, ak)),
          st_links = [(''Parenthood'', ''p1'', ''p2''), (''Parenthood'', ''p2'', ''p3''),
                      (''Marriage'', ''p1'', ''p3'')] \<rparr>"

definition \<Sigma>0 :: rep_spec where
  "\<Sigma>0 = \<lparr> rs_id_key = ''id'', rs_label = (\<lambda>C. C), rs_attr_key = (\<lambda>(c, a). a),
          rs_rel_type = (\<lambda>A. if A = ''Parenthood'' then ''PARENT_OF'' else ''MARRIED_TO''),
          rs_forward = (\<lambda>_. True) \<rparr>"

abbreviation age :: "oexpr \<Rightarrow> oexpr" where "age e \<equiv> OAttr e (''Person'', ''age'')"
abbreviation pname :: "oexpr \<Rightarrow> oexpr" where "pname e \<equiv> OAttr e (''Person'', ''name'')"

text \<open>\<open>context Person inv: self.age >= 0\<close>\<close>
definition I1 :: oinvariant where
  "I1 = \<lparr>inv_name = ''AgeNonNegative'', inv_ctx = ''Person'', inv_body = OBin BGe (age OSelf) (OIntLit 0)\<rparr>"

text \<open>\<open>context Person inv: self.children->forAll(c | c.age < self.age)\<close>\<close>
definition I2 :: oinvariant where
  "I2 = \<lparr>inv_name = ''ParentsOlder'', inv_ctx = ''Person'',
         inv_body = OIter IForAll (ONav OSelf ''Parenthood'' L2R) ''c'' (OBin BLt (age (OVar ''c'')) (age OSelf))\<rparr>"

text \<open>\<open>context Person inv: Person.allInstances()->select(p | p.name = self.name)->size() = 1\<close>\<close>
definition I3 :: oinvariant where
  "I3 = \<lparr>inv_name = ''UniqueName'', inv_ctx = ''Person'',
         inv_body = OBin (BEq EqVal)
                      (OUn USize (OIter ISelect (OAllInstances ''Person'') ''p''
                                   (OBin (BEq EqVal) (pname (OVar ''p'')) (pname OSelf))))
                      (OIntLit 1)\<rparr>"

text \<open>\<open>context Person inv: self.wife.oclIsUndefined() or self.wife.age >= 18\<close>\<close>
definition I4 :: oinvariant where
  "I4 = \<lparr>inv_name = ''AdultWife'', inv_ctx = ''Person'',
         inv_body = OBin BOr (OUn UIsUndef (ONav OSelf ''Marriage'' L2R))
                             (OBin BGe (age (ONav OSelf ''Marriage'' L2R)) (OIntLit 18))\<rparr>"

lemmas ex_defs = M0_def \<sigma>0_def \<Sigma>0_def I1_def I2_def I3_def I4_def slots0_def person_end_def

lemma examples_well_typed: "inv_wf M0 I1" "inv_wf M0 I2" "inv_wf M0 I3" "inv_wf M0 I4"
  by eval+

text \<open>The OCL semantics on the object model (no graph involved).\<close>

lemma examples_violations:
  "violations_list M0 \<sigma>0 I1 = []"
  "violations_list M0 \<sigma>0 I2 = [''p2'']"
  "violations_list M0 \<sigma>0 I3 = [''p1'', ''p3'']"
  "violations_list M0 \<sigma>0 I4 = []"
  by eval+

text \<open>The generated Cypher (abstract syntax).\<close>

value "compile \<Sigma>0 M0 I2"
value "compile \<Sigma>0 M0 I3"

lemma examples_rep_wf: "rep_wf \<Sigma>0 M0"
  by (simp add: rep_wf_def ex_defs class_names_def attr_ref_def)

subsection \<open>Code export\<close>

text \<open>
  The compiler (\<open>compile\<close>, \<open>tr\<close>), the type checker, the graph construction
  and the OCL evaluator are executable.  The Cypher semantics \<open>run_query\<close>
  is a specification: its records are functions, whose equality (needed
  for grouping and DISTINCT) has no code.
\<close>

export_code compile tr violation_query inv_wf typeof build node_of oeval violations_list
  in Scala module_name OclCypher

end
