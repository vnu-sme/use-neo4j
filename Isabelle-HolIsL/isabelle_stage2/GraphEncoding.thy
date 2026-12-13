theory GraphEncoding
  imports CypherSemantics OCL_Cypher_Foundations.ObjectModel
begin

section \<open>Encoding of an object model as a property graph\<close>

text \<open>
  The representation specification \<open>\<Sigma>\<close> fixes the vocabulary of the target
  graph: the property key that stores the object identifier, the label of
  each class, the property key of each attribute, the relationship type of
  each association and its physical direction.

  Rules of the encoding:
    (R1) every object becomes one node;
    (R2) a node carries the label of every class its object conforms to
         (dynamic class and all generalizations);
    (R3) the identifier is stored under the id key, every set slot of an
         applicable attribute under the attribute key (an unset optional
         attribute has no property);
    (R4) every link (A, l, r) becomes one relationship of type \<open>T(A)\<close>, from
         \<open>l\<close> to \<open>r\<close> if \<open>A\<close> is stored forward and from \<open>r\<close> to \<open>l\<close> otherwise.

  \<open>represents \<Sigma> M \<sigma> \<gamma> G\<close> states these rules as properties of an arbitrary
  graph \<open>G\<close> and an object-to-node map \<open>\<gamma>\<close>; the correctness theorem is proved
  for every such graph (for instance a graph loaded into Neo4j with its
  own node ids).  \<open>build\<close> is one executable construction, and
  \<open>build_represents\<close> proves that it satisfies the rules.
\<close>

record rep_spec =
  rs_id_key   :: pkey
  rs_label    :: "cname \<Rightarrow> label"
  rs_attr_key :: "cname \<times> aname \<Rightarrow> pkey"
  rs_rel_type :: "assoc_name \<Rightarrow> reltype"
  rs_forward  :: "assoc_name \<Rightarrow> bool"

definition rep_wf :: "rep_spec \<Rightarrow> uml_model \<Rightarrow> bool" where
  "rep_wf \<Sigma> M \<longleftrightarrow>
     inj_on (rs_label \<Sigma>) (set (class_names M)) \<and>
     inj_on (rs_attr_key \<Sigma>) (set (map attr_ref (m_attrs M))) \<and>
     (\<forall>d\<in>set (m_attrs M). rs_attr_key \<Sigma> (attr_ref d) \<noteq> rs_id_key \<Sigma>) \<and>
     inj_on (rs_rel_type \<Sigma>) (set (map as_name (m_assocs M)))"

fun gval_of_pval :: "pval \<Rightarrow> gval" where
  "gval_of_pval (PBool b) = GBool b"
| "gval_of_pval (PInt i) = GInt i"
| "gval_of_pval (PReal r) = GFloat r"
| "gval_of_pval (PString s) = GStr s"

definition orient :: "rep_spec \<Rightarrow> assoc_name \<Rightarrow> 'a \<times> 'a \<Rightarrow> 'a \<times> 'a" where
  "orient \<Sigma> A p = (if rs_forward \<Sigma> A then p else (snd p, fst p))"

subsection \<open>The representation relation\<close>

definition rel_pairs :: "pgraph \<Rightarrow> reltype \<Rightarrow> (nat \<times> nat) multiset" where
  "rel_pairs G T = mset (map (\<lambda>\<rho>. (pg_src G \<rho>, pg_tgt G \<rho>)) (filter (\<lambda>\<rho>. pg_type G \<rho> = T) (pg_rels G)))"

definition link_pairs :: "rep_spec \<Rightarrow> (oid \<Rightarrow> nat) \<Rightarrow> ostate \<Rightarrow> assoc_name \<Rightarrow> (nat \<times> nat) multiset" where
  "link_pairs \<Sigma> \<gamma> \<sigma> A =
     mset (map (\<lambda>(A', l, r). orient \<Sigma> A (\<gamma> l, \<gamma> r)) (filter (\<lambda>lk. fst lk = A) (st_links \<sigma>)))"

definition represents :: "rep_spec \<Rightarrow> uml_model \<Rightarrow> ostate \<Rightarrow> (oid \<Rightarrow> nat) \<Rightarrow> pgraph \<Rightarrow> bool" where
  "represents \<Sigma> M \<sigma> \<gamma> G \<longleftrightarrow>
     \<comment> \<open>R1\<close>
     inj_on \<gamma> (set (obj_ids \<sigma>)) \<and>
     distinct (pg_nodes G) \<and>
     mset (pg_nodes G) = mset (map \<gamma> (obj_ids \<sigma>)) \<and>
     \<comment> \<open>R2\<close>
     (\<forall>(ob, c)\<in>set (st_objects \<sigma>). \<forall>C\<in>set (class_names M).
        rs_label \<Sigma> C \<in> pg_labels G (\<gamma> ob) \<longleftrightarrow> subclass_of M c C) \<and>
     \<comment> \<open>R3\<close>
     (\<forall>ob\<in>set (obj_ids \<sigma>). pg_nprops G (\<gamma> ob) (rs_id_key \<Sigma>) = Some (GStr ob)) \<and>
     (\<forall>(ob, c)\<in>set (st_objects \<sigma>). \<forall>d. applicable M c d \<longrightarrow>
        pg_nprops G (\<gamma> ob) (rs_attr_key \<Sigma> (attr_ref d)) =
        map_option gval_of_pval (st_slots \<sigma> ob (attr_ref d))) \<and>
     \<comment> \<open>R4\<close>
     distinct (pg_rels G) \<and>
     (\<forall>A\<in>set (map as_name (m_assocs M)).
        rel_pairs G (rs_rel_type \<Sigma> A) = link_pairs \<Sigma> \<gamma> \<sigma> A)"

subsection \<open>An executable construction\<close>

fun pos :: "'a list \<Rightarrow> 'a \<Rightarrow> nat" where
  "pos [] x = 0"
| "pos (y # ys) x = (if x = y then 0 else Suc (pos ys x))"

lemma pos_less: "x \<in> set xs \<Longrightarrow> pos xs x < length xs"
  by (induction xs) auto

lemma nth_pos: "x \<in> set xs \<Longrightarrow> xs ! pos xs x = x"
  by (induction xs) auto

lemma pos_inj: "inj_on (pos xs) (set xs)"
  by (metis inj_onI nth_pos)

lemma pos_nth: "distinct xs \<Longrightarrow> i < length xs \<Longrightarrow> pos xs (xs ! i) = i"
proof (induction xs arbitrary: i)
  case (Cons y ys)
  then show ?case by (cases i) (auto simp: nth_mem)
qed simp

lemma map_pos_distinct: "distinct xs \<Longrightarrow> map (pos xs) xs = [0..<length xs]"
  by (rule nth_equalityI) (auto simp: pos_nth)

definition node_of :: "ostate \<Rightarrow> oid \<Rightarrow> nat" where
  "node_of \<sigma> = pos (obj_ids \<sigma>)"

definition build_labels :: "rep_spec \<Rightarrow> uml_model \<Rightarrow> ostate \<Rightarrow> nat \<Rightarrow> label set" where
  "build_labels \<Sigma> M \<sigma> n =
     (if n < length (st_objects \<sigma>) then
        rs_label \<Sigma> ` {C \<in> set (class_names M). subclass_of M (snd (st_objects \<sigma> ! n)) C}
      else {})"

definition build_nprops :: "rep_spec \<Rightarrow> uml_model \<Rightarrow> ostate \<Rightarrow> nat \<Rightarrow> pkey \<Rightarrow> gval option" where
  "build_nprops \<Sigma> M \<sigma> n k =
     (if n < length (st_objects \<sigma>) then
        (let (ob, c) = st_objects \<sigma> ! n in
         if k = rs_id_key \<Sigma> then Some (GStr ob)
         else case find (\<lambda>d. rs_attr_key \<Sigma> (attr_ref d) = k \<and> subclass_of M c (ad_owner d))
                         (m_attrs M) of
                None \<Rightarrow> None
              | Some d \<Rightarrow> map_option gval_of_pval (st_slots \<sigma> ob (attr_ref d)))
      else None)"

definition link_ends :: "rep_spec \<Rightarrow> ostate \<Rightarrow> nat \<Rightarrow> nat \<times> nat" where
  "link_ends \<Sigma> \<sigma> j =
     (case st_links \<sigma> ! j of (A, l, r) \<Rightarrow> orient \<Sigma> A (node_of \<sigma> l, node_of \<sigma> r))"

definition build :: "rep_spec \<Rightarrow> uml_model \<Rightarrow> ostate \<Rightarrow> pgraph" where
  "build \<Sigma> M \<sigma> =
     \<lparr> pg_nodes  = [0..<length (st_objects \<sigma>)],
       pg_rels   = [0..<length (st_links \<sigma>)],
       pg_labels = build_labels \<Sigma> M \<sigma>,
       pg_nprops = build_nprops \<Sigma> M \<sigma>,
       pg_type   = (\<lambda>j. rs_rel_type \<Sigma> (fst (st_links \<sigma> ! j))),
       pg_src    = (\<lambda>j. fst (link_ends \<Sigma> \<sigma> j)),
       pg_tgt    = (\<lambda>j. snd (link_ends \<Sigma> \<sigma> j)),
       pg_rprops = (\<lambda>_ _. None) \<rparr>"

subsection \<open>The construction satisfies the rules\<close>

lemma obj_nth_pos:
  assumes D: "distinct (obj_ids \<sigma>)" and IN: "(ob, c) \<in> set (st_objects \<sigma>)"
  shows "node_of \<sigma> ob < length (st_objects \<sigma>) \<and> st_objects \<sigma> ! node_of \<sigma> ob = (ob, c)"
proof -
  have OB: "ob \<in> set (obj_ids \<sigma>)" using IN by (force simp: obj_ids_def)
  have L: "node_of \<sigma> ob < length (st_objects \<sigma>)"
    using pos_less[OF OB] by (simp add: node_of_def obj_ids_def)
  have F: "fst (st_objects \<sigma> ! node_of \<sigma> ob) = ob"
    using nth_pos[OF OB] L by (simp add: node_of_def obj_ids_def)
  have "st_objects \<sigma> ! node_of \<sigma> ob \<in> set (st_objects \<sigma>)" using L by simp
  then have "class_of \<sigma> ob = Some (snd (st_objects \<sigma> ! node_of \<sigma> ob))"
    using F D by (metis in_objects_class_of prod.collapse)
  moreover have "class_of \<sigma> ob = Some c" using in_objects_class_of[OF D IN] .
  ultimately show ?thesis using L F by (metis option.inject prod.collapse)
qed

lemma find_Some_exists:
  assumes "x \<in> set xs" "P x"
  shows "\<exists>y. find P xs = Some y \<and> y \<in> set xs \<and> P y"
  using assms by (induction xs) auto

theorem build_represents:
  assumes WF: "model_wf M" and SC: "state_conforms M \<sigma>" and RW: "rep_wf \<Sigma> M"
  shows "represents \<Sigma> M \<sigma> (node_of \<sigma>) (build \<Sigma> M \<sigma>)"
proof -
  have D: "distinct (obj_ids \<sigma>)" using state_conforms_distinct[OF SC] .
  have R1: "mset (pg_nodes (build \<Sigma> M \<sigma>)) = mset (map (node_of \<sigma>) (obj_ids \<sigma>))"
    using map_pos_distinct[OF D] by (simp add: build_def node_of_def obj_ids_def)
  have R2: "\<forall>(ob, c)\<in>set (st_objects \<sigma>). \<forall>C\<in>set (class_names M).
        rs_label \<Sigma> C \<in> pg_labels (build \<Sigma> M \<sigma>) (node_of \<sigma> ob) \<longleftrightarrow> subclass_of M c C"
  proof (intro ballI, clarify)
    fix ob c C assume IN: "(ob, c) \<in> set (st_objects \<sigma>)" and CC: "C \<in> set (class_names M)"
    have INJ: "inj_on (rs_label \<Sigma>) (set (class_names M))" using RW by (simp add: rep_wf_def)
    show "rs_label \<Sigma> C \<in> pg_labels (build \<Sigma> M \<sigma>) (node_of \<sigma> ob) \<longleftrightarrow> subclass_of M c C"
      using obj_nth_pos[OF D IN] CC inj_onD[OF INJ]
      by (auto simp: build_def build_labels_def)
  qed
  have R3: "\<forall>ob\<in>set (obj_ids \<sigma>). pg_nprops (build \<Sigma> M \<sigma>) (node_of \<sigma> ob) (rs_id_key \<Sigma>) = Some (GStr ob)"
  proof
    fix ob assume "ob \<in> set (obj_ids \<sigma>)"
    then obtain c where IN: "(ob, c) \<in> set (st_objects \<sigma>)" by (auto simp: obj_ids_def)
    show "pg_nprops (build \<Sigma> M \<sigma>) (node_of \<sigma> ob) (rs_id_key \<Sigma>) = Some (GStr ob)"
      using obj_nth_pos[OF D IN] by (simp add: build_def build_nprops_def)
  qed
  have R3b: "\<forall>(ob, c)\<in>set (st_objects \<sigma>). \<forall>d. applicable M c d \<longrightarrow>
        pg_nprops (build \<Sigma> M \<sigma>) (node_of \<sigma> ob) (rs_attr_key \<Sigma> (attr_ref d)) =
        map_option gval_of_pval (st_slots \<sigma> ob (attr_ref d))"
  proof (intro ballI allI impI, clarify)
    fix ob c d assume IN: "(ob, c) \<in> set (st_objects \<sigma>)" and AP: "applicable M c d"
    have DA: "d \<in> set (m_attrs M)" "subclass_of M c (ad_owner d)" using AP by (auto simp: applicable_def)
    obtain d' where F: "find (\<lambda>e. rs_attr_key \<Sigma> (attr_ref e) = rs_attr_key \<Sigma> (attr_ref d) \<and>
                           subclass_of M c (ad_owner e)) (m_attrs M) = Some d'"
        and D'1: "d' \<in> set (m_attrs M)" and D'2: "rs_attr_key \<Sigma> (attr_ref d') = rs_attr_key \<Sigma> (attr_ref d)"
      using find_Some_exists[of d "m_attrs M" "\<lambda>d'. rs_attr_key \<Sigma> (attr_ref d') = rs_attr_key \<Sigma> (attr_ref d) \<and>
                           subclass_of M c (ad_owner d')"] DA by blast
    have "attr_ref d' = attr_ref d"
      using RW D'1 DA(1) D'2 unfolding rep_wf_def by (auto dest: inj_onD)
    moreover have "rs_attr_key \<Sigma> (attr_ref d) \<noteq> rs_id_key \<Sigma>" using RW DA(1) by (auto simp: rep_wf_def)
    ultimately show "pg_nprops (build \<Sigma> M \<sigma>) (node_of \<sigma> ob) (rs_attr_key \<Sigma> (attr_ref d)) =
        map_option gval_of_pval (st_slots \<sigma> ob (attr_ref d))"
      using obj_nth_pos[OF D IN] F by (simp add: build_def build_nprops_def)
  qed
  have R4: "\<forall>A\<in>set (map as_name (m_assocs M)).
        rel_pairs (build \<Sigma> M \<sigma>) (rs_rel_type \<Sigma> A) = link_pairs \<Sigma> (node_of \<sigma>) \<sigma> A"
  proof
    fix A assume A: "A \<in> set (map as_name (m_assocs M))"
    have TY: "rs_rel_type \<Sigma> (fst lk) = rs_rel_type \<Sigma> A \<longleftrightarrow> fst lk = A"
      if LKIN: "lk \<in> set (st_links \<sigma>)" for lk
    proof -
      obtain A' l r where LK: "lk = (A', l, r)" by (cases lk) auto
      obtain d where "find_assoc M A' = Some d" using state_conforms_link[OF SC LKIN[unfolded LK]] by blast
      then have "A' \<in> set (map as_name (m_assocs M))" by (force dest: find_assoc_Some)
      then show ?thesis using A RW LK by (auto simp: rep_wf_def dest: inj_onD)
    qed
    let ?L = "st_links \<sigma>"
    have "rel_pairs (build \<Sigma> M \<sigma>) (rs_rel_type \<Sigma> A) =
          mset (map (\<lambda>j. link_ends \<Sigma> \<sigma> j)
                 (filter (\<lambda>j. rs_rel_type \<Sigma> (fst (?L ! j)) = rs_rel_type \<Sigma> A) [0..<length ?L]))"
      by (simp add: rel_pairs_def build_def)
    also have "\<dots> = mset (map (\<lambda>j. (\<lambda>(A', l, r). orient \<Sigma> A' (node_of \<sigma> l, node_of \<sigma> r)) (?L ! j))
                 (filter (\<lambda>j. rs_rel_type \<Sigma> (fst (?L ! j)) = rs_rel_type \<Sigma> A) [0..<length ?L]))"
      by (simp add: link_ends_def)
    also have "\<dots> = mset (map (\<lambda>(A', l, r). orient \<Sigma> A' (node_of \<sigma> l, node_of \<sigma> r))
                 (filter (\<lambda>lk. rs_rel_type \<Sigma> (fst lk) = rs_rel_type \<Sigma> A) (map (nth ?L) [0..<length ?L])))"
      by (simp add: filter_map comp_def)
    also have "map (nth ?L) [0..<length ?L] = ?L" by (rule map_nth)
    also have "mset (map (\<lambda>(A', l, r). orient \<Sigma> A' (node_of \<sigma> l, node_of \<sigma> r))
                 (filter (\<lambda>lk. rs_rel_type \<Sigma> (fst lk) = rs_rel_type \<Sigma> A) ?L)) =
               link_pairs \<Sigma> (node_of \<sigma>) \<sigma> A"
    proof -
      have "filter (\<lambda>lk. rs_rel_type \<Sigma> (fst lk) = rs_rel_type \<Sigma> A) ?L = filter (\<lambda>lk. fst lk = A) ?L"
        using TY by (auto intro: filter_cong)
      moreover have "map (\<lambda>(A', l, r). orient \<Sigma> A' (node_of \<sigma> l, node_of \<sigma> r)) (filter (\<lambda>lk. fst lk = A) ?L)
                   = map (\<lambda>(A', l, r). orient \<Sigma> A (node_of \<sigma> l, node_of \<sigma> r)) (filter (\<lambda>lk. fst lk = A) ?L)"
        by (auto intro!: map_cong)
      ultimately show ?thesis by (simp only: link_pairs_def)
    qed
    finally show "rel_pairs (build \<Sigma> M \<sigma>) (rs_rel_type \<Sigma> A) = link_pairs \<Sigma> (node_of \<sigma>) \<sigma> A" .
  qed
  show ?thesis
    unfolding represents_def
    using R1 R2 R3 R3b R4 D
    by (simp add: build_def node_of_def pos_inj)
qed

end
