theory ObjectModel
  imports ClassModel
begin

section \<open>UML object diagram (system state)\<close>

text \<open>
  A system state (USE: snapshot; UML: a set of instance specifications)
  consists of objects with their dynamic class, the attribute slots of the
  objects, and the links of the associations.  A link is a triple
  (association, left object, right object).  As in USE, the links of a state
  form a set: the same triple occurs at most once, so navigating a to-many
  end yields a Set.
\<close>

datatype pval = PBool bool | PInt int | PReal real | PString string

fun pval_has_type :: "pval \<Rightarrow> ptype \<Rightarrow> bool" where
  "pval_has_type (PBool _) TBoolean = True"
| "pval_has_type (PInt _) TInteger = True"
| "pval_has_type (PReal _) TReal = True"
| "pval_has_type (PString _) TString = True"
| "pval_has_type _ _ = False"

record ostate =
  st_objects :: "(oid \<times> cname) list"
  st_slots   :: "oid \<Rightarrow> cname \<times> aname \<Rightarrow> pval option"
  st_links   :: "(assoc_name \<times> oid \<times> oid) list"

definition obj_ids :: "ostate \<Rightarrow> oid list" where
  "obj_ids \<sigma> = map fst (st_objects \<sigma>)"

definition class_of :: "ostate \<Rightarrow> oid \<Rightarrow> cname option" where
  "class_of \<sigma> ob = map_of (st_objects \<sigma>) ob"

text \<open>\<open>is_instance M \<sigma> ob C\<close>: \<open>ob\<close> is an object of the state whose dynamic class
  conforms to \<open>C\<close>.\<close>

definition is_instance :: "uml_model \<Rightarrow> ostate \<Rightarrow> oid \<Rightarrow> cname \<Rightarrow> bool" where
  "is_instance M \<sigma> ob C \<longleftrightarrow> (\<exists>c. class_of \<sigma> ob = Some c \<and> subclass_of M c C)"

definition applicable :: "uml_model \<Rightarrow> cname \<Rightarrow> attr_decl \<Rightarrow> bool" where
  "applicable M c d \<longleftrightarrow> d \<in> set (m_attrs M) \<and> subclass_of M c (ad_owner d)"

definition link_count :: "ostate \<Rightarrow> assoc_name \<Rightarrow> navdir \<Rightarrow> oid \<Rightarrow> nat" where
  "link_count \<sigma> A dir ob =
     length (filter (\<lambda>(A', l, r). A' = A \<and> (case dir of L2R \<Rightarrow> l | R2L \<Rightarrow> r) = ob)
                    (st_links \<sigma>))"

fun within :: "nat \<Rightarrow> upper \<Rightarrow> nat \<Rightarrow> bool" where
  "within lo (UBound u) n = (lo \<le> n \<and> n \<le> u)"
| "within lo UStar n = (lo \<le> n)"

definition state_conforms :: "uml_model \<Rightarrow> ostate \<Rightarrow> bool" where
  "state_conforms M \<sigma> \<longleftrightarrow>
     distinct (obj_ids \<sigma>) \<and>
     (\<forall>(ob, c)\<in>set (st_objects \<sigma>).
        c \<in> set (class_names M) \<and>
        (\<forall>cd\<in>set (m_classes M). cd_name cd = c \<longrightarrow> \<not> cd_abstract cd)) \<and>
     (\<forall>ob ak v. st_slots \<sigma> ob ak = Some v \<longrightarrow>
        (\<exists>c d. class_of \<sigma> ob = Some c \<and> applicable M c d \<and> attr_ref d = ak \<and>
               pval_has_type v (ad_type d))) \<and>
     (\<forall>(ob, c)\<in>set (st_objects \<sigma>). \<forall>d. applicable M c d \<and> ad_required d \<longrightarrow>
        st_slots \<sigma> ob (attr_ref d) \<noteq> None) \<and>
     (\<forall>(A, l, r)\<in>set (st_links \<sigma>). \<exists>d.
        find_assoc M A = Some d \<and>
        is_instance M \<sigma> l (ae_class (as_left d)) \<and>
        is_instance M \<sigma> r (ae_class (as_right d))) \<and>
     (\<forall>d\<in>set (m_assocs M). \<forall>(ob, c)\<in>set (st_objects \<sigma>).
        (subclass_of M c (ae_class (as_left d)) \<longrightarrow>
           within (ae_lower (as_right d)) (ae_upper (as_right d))
                  (link_count \<sigma> (as_name d) L2R ob)) \<and>
        (subclass_of M c (ae_class (as_right d)) \<longrightarrow>
           within (ae_lower (as_left d)) (ae_upper (as_left d))
                  (link_count \<sigma> (as_name d) R2L ob))) \<and>
     distinct (st_links \<sigma>)"

lemma class_of_Some_in:
  "class_of \<sigma> ob = Some c \<Longrightarrow> (ob, c) \<in> set (st_objects \<sigma>)"
  unfolding class_of_def by (rule map_of_SomeD)

lemma in_objects_class_of:
  assumes "distinct (obj_ids \<sigma>)" "(ob, c) \<in> set (st_objects \<sigma>)"
  shows "class_of \<sigma> ob = Some c"
  using assms unfolding class_of_def obj_ids_def by simp

lemma is_instance_in_ids:
  "is_instance M \<sigma> ob C \<Longrightarrow> ob \<in> set (obj_ids \<sigma>)"
  unfolding is_instance_def obj_ids_def
  by (auto dest!: class_of_Some_in intro: rev_image_eqI)

lemma is_instance_up:
  "is_instance M \<sigma> ob C \<Longrightarrow> subclass_of M C D \<Longrightarrow> is_instance M \<sigma> ob D"
  unfolding is_instance_def by (auto intro: subclass_trans)

lemma state_conforms_distinct:
  "state_conforms M \<sigma> \<Longrightarrow> distinct (obj_ids \<sigma>)"
  unfolding state_conforms_def by blast

lemma state_conforms_slot:
  "state_conforms M \<sigma> \<Longrightarrow> st_slots \<sigma> ob ak = Some v \<Longrightarrow>
   \<exists>c d. class_of \<sigma> ob = Some c \<and> applicable M c d \<and> attr_ref d = ak \<and>
         pval_has_type v (ad_type d)"
  unfolding state_conforms_def by blast

lemma state_conforms_link:
  "state_conforms M \<sigma> \<Longrightarrow> (A, l, r) \<in> set (st_links \<sigma>) \<Longrightarrow>
   \<exists>d. find_assoc M A = Some d \<and>
       is_instance M \<sigma> l (ae_class (as_left d)) \<and>
       is_instance M \<sigma> r (ae_class (as_right d))"
  unfolding state_conforms_def by fast

end
