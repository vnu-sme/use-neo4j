theory Base
  imports "HOL.Real" "HOL-Library.Multiset"
begin

section \<open>Shared vocabulary\<close>

text \<open>
  Names of the source model, of OCL variables and of the target graph are
  strings.  The two definitions below are the only arithmetic or string
  notions shared by the OCL and the Cypher semantics.  Both languages
  specify them in the same way:

    \<^item> Integer division truncates toward zero and the remainder has the sign
      of the dividend (OCL/USE: Java int division; Cypher/Neo4j: Java long
      division, JLS 15.17.2/15.17.3).
    \<^item> Strings are ordered lexicographically by character code, a proper
      prefix being smaller (USE: String.compareTo; Cypher: lexicographic by
      code point).  Characters are Isabelle's 8-bit \<open>char\<close>.

  Numbers are mathematical: OCL Integer and Cypher INTEGER are \<open>int\<close>, OCL
  Real and Cypher FLOAT are \<open>real\<close> (no overflow, rounding, NaN or infinity).
\<close>

type_synonym cname = string        \<comment> \<open>UML class\<close>
type_synonym aname = string        \<comment> \<open>UML attribute\<close>
type_synonym assoc_name = string   \<comment> \<open>UML association\<close>
type_synonym role_name = string    \<comment> \<open>UML association-end role\<close>
type_synonym oid = string          \<comment> \<open>stable object identifier\<close>
type_synonym vname = string        \<comment> \<open>OCL or Cypher variable\<close>
type_synonym label = string        \<comment> \<open>graph node label\<close>
type_synonym reltype = string      \<comment> \<open>graph relationship type\<close>
type_synonym pkey = string         \<comment> \<open>graph property key\<close>

subsection \<open>Integer division truncating toward zero\<close>

definition div_trunc :: "int \<Rightarrow> int \<Rightarrow> int" where
  "div_trunc a b = sgn a * sgn b * (\<bar>a\<bar> div \<bar>b\<bar>)"

definition mod_trunc :: "int \<Rightarrow> int \<Rightarrow> int" where
  "mod_trunc a b = a - b * div_trunc a b"

lemma div_mod_trunc_examples:
  "div_trunc (-7) 2 = -3" "mod_trunc (-7) 2 = -1"
  "div_trunc 7 (-2) = -3" "mod_trunc 7 (-2) = 1"
  "div_trunc 7 2 = 3"     "mod_trunc 7 2 = 1"
  by (simp_all add: div_trunc_def mod_trunc_def)

subsection \<open>Lexicographic string order\<close>

fun str_less :: "string \<Rightarrow> string \<Rightarrow> bool" where
  "str_less [] ys = (ys \<noteq> [])"
| "str_less (x # xs) [] = False"
| "str_less (x # xs) (y # ys) =
     ((of_char x :: nat) < of_char y \<or> (x = y \<and> str_less xs ys))"

lemma str_less_irrefl[simp]: "\<not> str_less xs xs"
  by (induction xs) auto

lemma str_less_examples:
  "str_less ''abc'' ''abd''" "str_less ''ab'' ''abc''" "\<not> str_less ''b'' ''abc''"
  by simp_all

subsection \<open>Option-valued maps over multisets\<close>

text \<open>
  Both semantics compute bags (multisets).  An evaluation step may fail
  (\<open>None\<close>); a bag operation fails when one of its elements fails.
\<close>

definition mmap_opt :: "('a \<Rightarrow> 'b option) \<Rightarrow> 'a multiset \<Rightarrow> 'b multiset option" where
  "mmap_opt f A =
     (if \<exists>x\<in>#A. f x = None then None else Some (image_mset (the \<circ> f) A))"

definition mbind_opt :: "('a \<Rightarrow> 'b multiset option) \<Rightarrow> 'a multiset \<Rightarrow> 'b multiset option" where
  "mbind_opt f A =
     (if \<exists>x\<in>#A. f x = None then None else Some (\<Sum>x\<in>#A. the (f x)))"

lemma mmap_opt_Some:
  assumes "\<forall>x\<in>#A. f x = Some (g x)"
  shows "mmap_opt f A = Some (image_mset g A)"
  using assms unfolding mmap_opt_def by (auto intro!: image_mset_cong)

lemma mbind_opt_Some:
  assumes "\<forall>x\<in>#A. f x = Some (g x)"
  shows "mbind_opt f A = Some (\<Sum>x\<in>#A. g x)"
proof -
  have "(\<Sum>x\<in>#A. the (f x)) = (\<Sum>x\<in>#A. g x)"
    using assms by (intro arg_cong[where f = sum_mset] image_mset_cong) auto
  then show ?thesis using assms unfolding mbind_opt_def by auto
qed

lemma mmap_opt_empty[simp]: "mmap_opt f {#} = Some {#}"
  by (simp add: mmap_opt_def)

lemma mbind_opt_single[simp]: "mbind_opt f {#x#} = f x"
  by (cases "f x") (auto simp: mbind_opt_def)

lemma mmap_opt_single[simp]: "mmap_opt f {#x#} = map_option (\<lambda>y. {#y#}) (f x)"
  by (cases "f x") (auto simp: mmap_opt_def)

end
