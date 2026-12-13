theory ClassModel
  imports Base
begin

section \<open>UML class diagram (class model)\<close>

text \<open>
  A class model in the fragment supported by the transformation: classes
  with (multiple) generalization, scalar primitive attributes, and binary
  associations.  All components are lists, so that every function of the
  compiler that inspects the model is executable (code export).
\<close>

datatype ptype = TBoolean | TInteger | TReal | TString

record class_decl =
  cd_name     :: cname
  cd_abstract :: bool
  cd_parents  :: "cname list"

text \<open>An attribute has a primitive type and multiplicity \<open>[1..1]\<close> (required)
  or \<open>[0..1]\<close> (optional).\<close>

record attr_decl =
  ad_owner    :: cname
  ad_name     :: aname
  ad_type     :: ptype
  ad_required :: bool

datatype upper = UBound nat | UStar

record assoc_end =
  ae_class  :: cname
  ae_role   :: role_name
  ae_lower  :: nat
  ae_upper  :: upper

record assoc_decl =
  as_name  :: assoc_name
  as_left  :: assoc_end
  as_right :: assoc_end

record uml_model =
  m_classes :: "class_decl list"
  m_attrs   :: "attr_decl list"
  m_assocs  :: "assoc_decl list"

definition class_names :: "uml_model \<Rightarrow> cname list" where
  "class_names M = map cd_name (m_classes M)"

definition attr_ref :: "attr_decl \<Rightarrow> cname \<times> aname" where
  "attr_ref d = (ad_owner d, ad_name d)"

subsection \<open>Generalization\<close>

definition parent_rel :: "uml_model \<Rightarrow> (cname \<times> cname) set" where
  "parent_rel M = set (concat (map (\<lambda>c. map (Pair (cd_name c)) (cd_parents c)) (m_classes M)))"

text \<open>\<open>subclass_of M c d\<close>: \<open>c\<close> is \<open>d\<close> or a (direct or indirect) specialization of \<open>d\<close>.\<close>

definition subclass_of :: "uml_model \<Rightarrow> cname \<Rightarrow> cname \<Rightarrow> bool" where
  "subclass_of M c d \<longleftrightarrow> (c, d) \<in> (parent_rel M)\<^sup>*"

lemma subclass_refl[simp]: "subclass_of M c c"
  by (simp add: subclass_of_def)

lemma subclass_trans: "subclass_of M a b \<Longrightarrow> subclass_of M b c \<Longrightarrow> subclass_of M a c"
  unfolding subclass_of_def by (rule rtrancl_trans)

lemma finite_parent_rel: "finite (parent_rel M)"
  by (simp add: parent_rel_def)

lemma subclass_code[code]:
  "subclass_of M c d \<longleftrightarrow>
     c = d \<or> (c, d) \<in> ntrancl (card (parent_rel M) - 1) (parent_rel M)"
  unfolding subclass_of_def finite_trancl_ntranl[OF finite_parent_rel, symmetric]
  by (auto simp: rtrancl_eq_or_trancl)

subsection \<open>Executable lookups\<close>

definition find_attr :: "uml_model \<Rightarrow> cname \<times> aname \<Rightarrow> attr_decl option" where
  "find_attr M ak = find (\<lambda>d. attr_ref d = ak) (m_attrs M)"

definition find_assoc :: "uml_model \<Rightarrow> assoc_name \<Rightarrow> assoc_decl option" where
  "find_assoc M A = find (\<lambda>d. as_name d = A) (m_assocs M)"

text \<open>A navigation is resolved to an association and a logical direction:
  \<open>L2R\<close> navigates from the left end to the right end (using the role of the
  right end), \<open>R2L\<close> the other way round.\<close>

datatype navdir = L2R | R2L

fun near_end :: "navdir \<Rightarrow> assoc_decl \<Rightarrow> assoc_end" where
  "near_end L2R d = as_left d"
| "near_end R2L d = as_right d"

fun far_end :: "navdir \<Rightarrow> assoc_decl \<Rightarrow> assoc_end" where
  "far_end L2R d = as_right d"
| "far_end R2L d = as_left d"

fun upper_le_one :: "upper \<Rightarrow> bool" where
  "upper_le_one (UBound n) = (n \<le> 1)"
| "upper_le_one UStar = False"

subsection \<open>Well-formed class models\<close>

definition model_wf :: "uml_model \<Rightarrow> bool" where
  "model_wf M \<longleftrightarrow>
     distinct (class_names M) \<and>
     distinct (map attr_ref (m_attrs M)) \<and>
     distinct (map as_name (m_assocs M)) \<and>
     (\<forall>c\<in>set (m_classes M). set (cd_parents c) \<subseteq> set (class_names M)) \<and>
     (\<forall>d\<in>set (m_attrs M). ad_owner d \<in> set (class_names M)) \<and>
     (\<forall>d\<in>set (m_assocs M).
        ae_class (as_left d) \<in> set (class_names M) \<and>
        ae_class (as_right d) \<in> set (class_names M)) \<and>
     acyclic (parent_rel M)"

lemma find_attr_Some:
  "find_attr M ak = Some d \<Longrightarrow> d \<in> set (m_attrs M) \<and> attr_ref d = ak"
  unfolding find_attr_def by (auto dest: find_Some_iff[THEN iffD1] simp: find_Some_iff)

lemma find_attr_unique:
  assumes "distinct (map attr_ref (m_attrs M))" "d \<in> set (m_attrs M)"
  shows "find_attr M (attr_ref d) = Some d"
proof -
  obtain i where I: "i < length (m_attrs M)" "m_attrs M ! i = d"
    using assms(2) by (auto simp: in_set_conv_nth)
  have "\<forall>j<i. attr_ref (m_attrs M ! j) \<noteq> attr_ref d"
    using assms(1) I by (auto simp: distinct_conv_nth)
  then show ?thesis
    unfolding find_attr_def find_Some_iff using I by auto
qed

lemma find_assoc_Some:
  "find_assoc M A = Some d \<Longrightarrow> d \<in> set (m_assocs M) \<and> as_name d = A"
  unfolding find_assoc_def by (auto simp: find_Some_iff)

end
