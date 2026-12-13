theory TestModel
  imports Printer
begin

section \<open>Test model, encodings and invariants\<close>

text \<open>
  An abstract class, single and multiple generalisation (\<open>TA\<close> specialises
  \<open>Student\<close> and \<open>Employee\<close>), optional and required attributes of every
  primitive type except Boolean, to-one and to-many ends.  Two encodings:
  \<open>\<Sigma>1\<close> stores \<open>Supervision\<close> backwards, \<open>\<Sigma>2\<close> stores every association
  backwards and uses other property keys.
\<close>

definition pend :: "cname \<Rightarrow> role_name \<Rightarrow> upper \<Rightarrow> assoc_end" where
  "pend c role u = \<lparr>ae_class = c, ae_role = role, ae_lower = 0, ae_upper = u\<rparr>"

definition cls :: "cname \<Rightarrow> bool \<Rightarrow> cname list \<Rightarrow> class_decl" where
  "cls n a ps = \<lparr>cd_name = n, cd_abstract = a, cd_parents = ps\<rparr>"

definition att :: "cname \<Rightarrow> aname \<Rightarrow> ptype \<Rightarrow> bool \<Rightarrow> attr_decl" where
  "att c n t r = \<lparr>ad_owner = c, ad_name = n, ad_type = t, ad_required = r\<rparr>"

definition Mt :: uml_model where
  "Mt = \<lparr> m_classes = [cls ''Named'' True [], cls ''Person'' False [''Named''],
                       cls ''Student'' False [''Person''], cls ''Employee'' False [''Person''],
                       cls ''TA'' False [''Student'', ''Employee'']],
          m_attrs = [att ''Named'' ''name'' TString False, att ''Person'' ''age'' TInteger True,
                     att ''Person'' ''height'' TReal False, att ''Student'' ''gpa'' TReal True,
                     att ''Employee'' ''salary'' TInteger False],
          m_assocs = [\<lparr>as_name = ''Parenthood'', as_left = pend ''Person'' ''parents'' (UBound 2),
                                               as_right = pend ''Person'' ''children'' UStar\<rparr>,
                      \<lparr>as_name = ''Marriage'', as_left = pend ''Person'' ''husband'' (UBound 1),
                                             as_right = pend ''Person'' ''wife'' (UBound 1)\<rparr>,
                      \<lparr>as_name = ''Supervision'', as_left = pend ''Employee'' ''supervisor'' (UBound 1),
                                                as_right = pend ''Student'' ''students'' UStar\<rparr>] \<rparr>"

definition \<Sigma>1 :: rep_spec where
  "\<Sigma>1 = \<lparr> rs_id_key = ''oid'', rs_label = (\<lambda>C. ''Isa'' @ C), rs_attr_key = (\<lambda>(c, a). a),
          rs_rel_type = (\<lambda>A. ''ISA_'' @ A), rs_forward = (\<lambda>A. A \<noteq> ''Supervision'') \<rparr>"

definition \<Sigma>2 :: rep_spec where
  "\<Sigma>2 = \<lparr> rs_id_key = ''key'', rs_label = (\<lambda>C. ''Isa2'' @ C), rs_attr_key = (\<lambda>(c, a). c @ ''_'' @ a),
          rs_rel_type = (\<lambda>A. ''ISA2_'' @ A), rs_forward = (\<lambda>A. False) \<rparr>"

lemma Mt_wf: "model_wf Mt"
proof -
  have "parent_rel Mt \<subseteq> measure (\<lambda>c. if c = ''Named'' then 3 else if c = ''Person'' then 2
                                        else if c = ''TA'' then 0 else (1::nat))"
    by (auto simp: parent_rel_def Mt_def cls_def)
  then have ACY: "acyclic (parent_rel Mt)" by (meson wf_acyclic wf_measure wf_subset)
  show ?thesis
    unfolding model_wf_def using ACY
    by (simp add: Mt_def cls_def att_def pend_def class_names_def attr_ref_def)
qed

lemma \<Sigma>1_wf: "rep_wf \<Sigma>1 Mt" and \<Sigma>2_wf: "rep_wf \<Sigma>2 Mt"
  by (simp_all add: rep_wf_def \<Sigma>1_def \<Sigma>2_def Mt_def cls_def att_def class_names_def attr_ref_def)

subsection \<open>Invariants\<close>

abbreviation nm :: "oexpr \<Rightarrow> oexpr" where "nm e \<equiv> OAttr e (''Named'', ''name'')"
abbreviation ht :: "oexpr \<Rightarrow> oexpr" where "ht e \<equiv> OAttr e (''Person'', ''height'')"
abbreviation gpa :: "oexpr \<Rightarrow> oexpr" where "gpa e \<equiv> OAttr e (''Student'', ''gpa'')"
abbreviation sal :: "oexpr \<Rightarrow> oexpr" where "sal e \<equiv> OAttr e (''Employee'', ''salary'')"
abbreviation children :: "oexpr \<Rightarrow> oexpr" where "children e \<equiv> ONav e ''Parenthood'' L2R"
abbreviation parents :: "oexpr \<Rightarrow> oexpr" where "parents e \<equiv> ONav e ''Parenthood'' R2L"
abbreviation wife :: "oexpr \<Rightarrow> oexpr" where "wife e \<equiv> ONav e ''Marriage'' L2R"
abbreviation husband :: "oexpr \<Rightarrow> oexpr" where "husband e \<equiv> ONav e ''Marriage'' R2L"
abbreviation students :: "oexpr \<Rightarrow> oexpr" where "students e \<equiv> ONav e ''Supervision'' L2R"
abbreviation supervisor :: "oexpr \<Rightarrow> oexpr" where "supervisor e \<equiv> ONav e ''Supervision'' R2L"

definition mk_inv :: "string \<Rightarrow> cname \<Rightarrow> oexpr \<Rightarrow> oinvariant" where
  "mk_inv n c b = \<lparr>inv_name = n, inv_ctx = c, inv_body = b\<rparr>"

definition invs :: "oinvariant list" where
  "invs = [
    mk_inv ''AgeNonNeg'' ''Person'' (OBin BGe (age OSelf) (OIntLit 0)),
    mk_inv ''ParentsOlder'' ''Person''
      (OIter IForAll (children OSelf) ''c'' (OBin BLt (age (OVar ''c'')) (age OSelf))),
    mk_inv ''UniqueName'' ''Person''
      (OBin (BEq EqVal) (OUn USize (OIter ISelect (OAllInstances ''Person'') ''p''
                                     (OBin (BEq EqVal) (nm (OVar ''p'')) (nm OSelf)))) (OIntLit 1)),
    mk_inv ''AdultWife'' ''Person''
      (OBin BOr (OUn UIsUndef (wife OSelf)) (OBin BGe (age (wife OSelf)) (OIntLit 18))),
    mk_inv ''NotOwnParent'' ''Person''
      (OBin BAnd (OBin BExcludes (parents OSelf) OSelf) (OBin BLe (OUn USize (parents OSelf)) (OIntLit 2))),
    mk_inv ''MarriageImplies'' ''Person''
      (OBin BImplies (OUn UIsUndef (husband OSelf)) (OUn UIsUndef (wife OSelf))),
    mk_inv ''LetIf'' ''Person''
      (OLet ''a'' TInt (age OSelf)
         (OIf (OBin BGt (OVar ''a'') (OIntLit 60)) (OUn UNotEmpty (children OSelf)) (OBoolLit True))),
    mk_inv ''ModXorDiv'' ''Person''
      (OBin BXor (OBin (BEq EqVal) (OBin BMod (age OSelf) (OIntLit 2)) (OIntLit 0))
                 (OBin BGt (OBin BDiv (age OSelf) (OIntLit 10)) (OIntLit 3))),
    mk_inv ''DivByZero'' ''Person''
      (OBin BGe (OBin BDiv (OIntLit 100) (OBin BSub (age OSelf) (OIntLit 40))) (OIntLit 0)),
    mk_inv ''ChildAgeSum'' ''Person''
      (OBin BLe (OUn USum (OIter ICollect (children OSelf) ''c'' (age (OVar ''c'')))) (OIntLit 100)),
    mk_inv ''RejectName'' ''Person''
      (OUn UIsEmpty (OIter IReject (children OSelf) ''c'' (OBin (BEq EqVal) (nm (OVar ''c'')) (nm OSelf)))),
    mk_inv ''TallerChild'' ''Person''
      (OBin BOr (OIter IExists (children OSelf) ''c'' (OBin BGt (ht (OVar ''c'')) (ht OSelf)))
                (OUn UIsEmpty (children OSelf))),
    mk_inv ''BagNames'' ''Person''
      (OBin (BEq EqBag) (OIter ICollect (children OSelf) ''c'' (nm (OVar ''c'')))
                        (OIter ICollect (parents OSelf) ''p'' (nm (OVar ''p'')))),
    mk_inv ''SetNeq'' ''Person'' (OBin (BNeq EqSet) (children OSelf) (parents OSelf)),
    mk_inv ''StudentGpa'' ''Student''
      (OBin BOr (OBin BGe (gpa OSelf) (ORealLit 2)) (OBin BLt (age OSelf) (OIntLit 20))),
    mk_inv ''StudentsYoung'' ''Person''
      (OBin BImplies (OBin BIncludes (OAllInstances ''Student'') OSelf) (OBin BLt (age OSelf) (OIntLit 30))),
    mk_inv ''CountSelfSalary'' ''Person''
      (OBin BAnd (OBin (BEq EqVal) (OBin BCount (OAllInstances ''Person'') OSelf) (OIntLit 1))
                 (OBin BGe (OUn USum (OIter ICollect (OAllInstances ''Employee'') ''e'' (sal (OVar ''e''))))
                           (OIntLit 0))),
    mk_inv ''HeightArith'' ''Person''
      (OBin BLt (OBin BSub (OBin BMul (ht OSelf) (ORealLit 2)) (ORealLit (3/2))) (age OSelf)),
    mk_inv ''NotAnnOrYoung'' ''Person''
      (OBin BOr (OBin (BNeq EqVal) (nm OSelf) (OStrLit ''Ann'')) (OBin BLt (age OSelf) (OIntLit 45))),
    mk_inv ''NegNot'' ''Person'' (OUn UNot (OBin BGt (OUn UNeg (age OSelf)) (OIntLit 0))),
    mk_inv ''NameOrder'' ''Person''
      (OBin BOr (OBin BLt (nm OSelf) (OStrLit ''M'')) (OUn UIsUndef (nm OSelf))),
    mk_inv ''SupervisorPaid'' ''Student''
      (OBin BOr (OUn UIsUndef (supervisor OSelf)) (OBin BGt (sal (supervisor OSelf)) (OIntLit 1000))),
    mk_inv ''GoodStudents'' ''Employee''
      (OIter IForAll (students OSelf) ''s'' (OBin BGe (gpa (OVar ''s'')) (ORealLit 3))),
    mk_inv ''GpaSum'' ''Employee''
      (OBin BLt (OUn USum (OIter ICollect (students OSelf) ''s'' (gpa (OVar ''s'')))) (ORealLit 10)),
    mk_inv ''IfUndefCond'' ''Person''
      (OIf (OBin BGt (ht OSelf) (ORealLit (3/2))) (OBin BGe (age OSelf) (OIntLit 10)) (OBoolLit True)),
    mk_inv ''ParentAgeIncl'' ''Person''
      (OBin BOr (OUn UIsEmpty (parents OSelf))
                (OBin BIncludes (OIter ICollect (parents OSelf) ''p'' (age (OVar ''p'')))
                                (OBin BAdd (age OSelf) (OIntLit 30)))),
    mk_inv ''TaSalary'' ''TA'' (OBin BOr (OUn UIsUndef (sal OSelf)) (OBin BGt (gpa OSelf) (ORealLit 3))),
    mk_inv ''NamedHasName'' ''Named'' (OBin (BEq EqVal) (OUn UIsUndef (nm OSelf)) (OBoolLit False)),
    mk_inv ''SelectSetEq'' ''Person''
      (OBin (BEq EqSet) (OIter ISelect (children OSelf) ''c'' (OBin BGt (age (OVar ''c'')) (OIntLit 5)))
                        (children OSelf)),
    mk_inv ''HeightNeqAge'' ''Person'' (OBin (BNeq EqVal) (ht OSelf) (age OSelf)),
    mk_inv ''CountNullName'' ''Person''
      (OBin BLe (OBin BCount (OIter ICollect (children OSelf) ''c'' (nm (OVar ''c''))) (nm OSelf)) (OIntLit 1)),
    mk_inv ''SumHeights'' ''Person''
      (OBin BGe (OUn USum (OIter ICollect (children OSelf) ''c'' (ht (OVar ''c'')))) (OIntLit 0)),
    mk_inv ''GrandchildrenShadow'' ''Person''
      (OIter IForAll (children OSelf) ''c''
         (OIter IForAll (children (OVar ''c'')) ''c'' (OBin BLt (age (OVar ''c'')) (age OSelf)))),
    mk_inv ''LetShadow'' ''Person''
      (OLet ''x'' TInt (age OSelf)
         (OLet ''x'' TInt (OBin BSub (OVar ''x'') (OIntLit 1)) (OBin BGe (OVar ''x'') (OIntLit 0)))),
    mk_inv ''NestedEq'' ''Person''
      (OBin (BEq EqVal) (OBin (BEq EqVal) (age OSelf) (OIntLit 1))
                        (OBin (BEq EqVal) (nm OSelf) (OStrLit ''Ann''))),
    mk_inv ''ExtentSizes'' ''Person''
      (OBin BLe (OUn USize (OAllInstances ''TA'')) (OUn USize (OAllInstances ''Student''))),
    mk_inv ''WifeOfWife'' ''Person''
      (OBin BOr (OUn UIsUndef (wife (wife OSelf))) (OBin (BNeq EqVal) (wife (wife OSelf)) OSelf))
  ]"

subsection \<open>States\<close>

text \<open>Generated states write strings as \<open>ss (STR ''...'')\<close>, so that the code
  generated for them keeps native strings.\<close>

abbreviation ss :: "String.literal \<Rightarrow> string" where "ss \<equiv> String.explode"

definition mkst :: "(oid \<times> cname) list \<Rightarrow> ((oid \<times> (cname \<times> aname)) \<times> pval) list
                     \<Rightarrow> (assoc_name \<times> oid \<times> oid) list \<Rightarrow> ostate" where
  "mkst objs sl lks = \<lparr>st_objects = objs, st_slots = (\<lambda>ob ak. map_of sl (ob, ak)), st_links = lks\<rparr>"

text \<open>An executable check of \<open>state_conforms\<close> for states built by \<open>mkst\<close>
  (the slot conditions are checked on the slot list).  Used only to make
  sure that the generated states satisfy the hypotheses of the theorem.\<close>

definition conf_check :: "uml_model \<Rightarrow> (oid \<times> cname) list \<Rightarrow> ((oid \<times> (cname \<times> aname)) \<times> pval) list
                          \<Rightarrow> (assoc_name \<times> oid \<times> oid) list \<Rightarrow> bool" where
  "conf_check M objs sl lks \<longleftrightarrow>
     (let \<sigma> = mkst objs sl lks in
     distinct (map fst objs) \<and> distinct (map fst sl) \<and>
     (\<forall>(ob, c)\<in>set objs. c \<in> set (class_names M) \<and>
        (\<forall>cd\<in>set (m_classes M). cd_name cd = c \<longrightarrow> \<not> cd_abstract cd)) \<and>
     (\<forall>((ob, ak), v)\<in>set sl. case class_of \<sigma> ob of None \<Rightarrow> False | Some c \<Rightarrow>
        (\<exists>d\<in>set (m_attrs M). subclass_of M c (ad_owner d) \<and> attr_ref d = ak \<and> pval_has_type v (ad_type d))) \<and>
     (\<forall>(ob, c)\<in>set objs. \<forall>d\<in>set (m_attrs M). subclass_of M c (ad_owner d) \<and> ad_required d \<longrightarrow>
        map_of sl (ob, attr_ref d) \<noteq> None) \<and>
     (\<forall>(A, l, r)\<in>set lks. case find_assoc M A of None \<Rightarrow> False | Some d \<Rightarrow>
        is_instance M \<sigma> l (ae_class (as_left d)) \<and> is_instance M \<sigma> r (ae_class (as_right d))) \<and>
     (\<forall>d\<in>set (m_assocs M). \<forall>(ob, c)\<in>set objs.
        (subclass_of M c (ae_class (as_left d)) \<longrightarrow>
           within (ae_lower (as_right d)) (ae_upper (as_right d)) (link_count \<sigma> (as_name d) L2R ob)) \<and>
        (subclass_of M c (ae_class (as_right d)) \<longrightarrow>
           within (ae_lower (as_left d)) (ae_upper (as_left d)) (link_count \<sigma> (as_name d) R2L ob))) \<and>
     distinct lks)"

end
