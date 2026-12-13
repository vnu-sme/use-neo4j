theory PropertyGraph
  imports Base
begin

section \<open>Property graphs (Neo4j data model)\<close>

text \<open>
  A property graph in the sense of Neo4j / openCypher: nodes carry a set of
  labels and a property map; a relationship has exactly one type, a source
  and a target node, and a property map.  Node and relationship identities
  are natural numbers.  Property values are the scalar types of the
  fragment; list-valued properties are outside the fragment.
\<close>

datatype gval = GBool bool | GInt int | GFloat real | GStr string

record pgraph =
  pg_nodes  :: "nat list"
  pg_rels   :: "nat list"
  pg_labels :: "nat \<Rightarrow> label set"
  pg_nprops :: "nat \<Rightarrow> pkey \<Rightarrow> gval option"
  pg_type   :: "nat \<Rightarrow> reltype"
  pg_src    :: "nat \<Rightarrow> nat"
  pg_tgt    :: "nat \<Rightarrow> nat"
  pg_rprops :: "nat \<Rightarrow> pkey \<Rightarrow> gval option"

definition pgraph_wf :: "pgraph \<Rightarrow> bool" where
  "pgraph_wf G \<longleftrightarrow>
     distinct (pg_nodes G) \<and> distinct (pg_rels G) \<and>
     (\<forall>r\<in>set (pg_rels G). pg_src G r \<in> set (pg_nodes G) \<and> pg_tgt G r \<in> set (pg_nodes G)) \<and>
     (\<forall>n\<in>set (pg_nodes G). finite (pg_labels G n))"

end
