theory IndependentSource
  imports UML_OCL_Graph_Verification.OclCypherCorrectness
begin

section \<open>A source semantics that reads the UML snapshot directly\<close>

text \<open>
  The source observations used by transformation_correct and
  ocl_cypher_correct (snapshot_attr_observation, snapshot_nav_observation,
  snapshot_scan_observation in Adequacy.thy) are phrased through the
  representation specification Sigma and the builder functions.  This theory
  gives a second, snapshot-native reading of the three observations that
  mentions neither Sigma nor any build_* function:

    attribute  -- the values stored in the slot of the object;
    navigation -- the links of the association, read at the near end and
                  mapped to the far end;
    extent     -- the objects whose dynamic class is a subclass of c.

  The bridge lemmas below prove that the Sigma-based observations coincide
  with the native ones on every key that a well-typed OCL expression can
  reach.  These proofs are where the injectivity conditions of rep_spec_wf
  and the slot/link conditions of snapshot_conforms are actually needed.
  The main theorem ocl_cypher_correct_independent then states end-to-end
  correctness with Sigma occurring only on the graph/query side.
\<close>


subsection \<open>Native observations\<close>

text \<open>Conversion of a single UML value into a semantic value.\<close>

fun uml_value_sem :: "uml_value \<Rightarrow> sem_value" where
  "uml_value_sem (VBool b) = SBool b"
| "uml_value_sem (VInt i) = SInt i"
| "uml_value_sem (VReal r) = SReal r"
| "uml_value_sem (VString x) = SString x"
| "uml_value_sem (VObj x) = SObject x"

text \<open>
  Reading of the value list of a slot: an empty slot is undefined, a single
  value is that value, and a multi-valued slot is the collection of its
  values.  (The last case is unreachable for admitted models, but it keeps
  the native reading honest: scalarity is proved below, not assumed.)
\<close>

fun slot_sem :: "uml_value list \<Rightarrow> sem_value" where
  "slot_sem [] = SUndefined"
| "slot_sem [v] = uml_value_sem v"
| "slot_sem vs = SCollection (map uml_value_sem vs)"

text \<open>An attribute key ak is applicable at object i if i is an object of S
  and some declared attribute with key ak applies to its dynamic class.\<close>

definition attr_applicable_at ::
  "'e class_model \<Rightarrow> snapshot \<Rightarrow> oid \<Rightarrow> cname \<times> aname \<Rightarrow> bool" where
  "attr_applicable_at M S i ak \<longleftrightarrow>
     (\<exists>ob\<in>snap_objects S. obj_id ob = i \<and>
        (\<exists>a\<in>model_attributes M.
           attr_key_of a = ak \<and> applicable_attribute M (obj_class ob) a))"

text \<open>The slot of object i for attribute key ak.\<close>

definition the_slot :: "snapshot \<Rightarrow> oid \<Rightarrow> cname \<times> aname \<Rightarrow> slot_instance" where
  "the_slot S i ak = (THE sl. sl \<in> snap_slots S \<and> slot_key_of sl = (i, ak))"

definition native_attr ::
  "'e class_model \<Rightarrow> snapshot \<Rightarrow> oid \<Rightarrow> cname \<times> aname \<Rightarrow> sem_value" where
  "native_attr M S i ak =
     (if attr_applicable_at M S i ak
      then slot_sem (slot_values (the_slot S i ak))
      else SUndefined)"

text \<open>Near and far end of a link for a logical navigation direction.\<close>

definition nav_near :: "nav_ref \<Rightarrow> link_instance \<Rightarrow> oid" where
  "nav_near n l =
     (case nav_direction n of LeftToRight \<Rightarrow> link_left l | RightToLeft \<Rightarrow> link_right l)"

definition nav_far :: "nav_ref \<Rightarrow> link_instance \<Rightarrow> oid" where
  "nav_far n l =
     (case nav_direction n of LeftToRight \<Rightarrow> link_right l | RightToLeft \<Rightarrow> link_left l)"

definition native_nav_links :: "snapshot \<Rightarrow> oid \<Rightarrow> nav_ref \<Rightarrow> link_instance set" where
  "native_nav_links S i n =
     {l \<in> snap_links S. link_assoc l = nav_assoc_key n \<and> nav_near n l = i}"

definition native_nav_ids :: "snapshot \<Rightarrow> oid \<Rightarrow> nav_ref \<Rightarrow> oid set" where
  "native_nav_ids S i n = nav_far n ` native_nav_links S i n"

text \<open>Set navigation returns each reached object once; Bag navigation returns
  one occurrence per link (same enumeration machinery as Adequacy.thy).\<close>

definition native_nav ::
  "snapshot \<Rightarrow> oid \<Rightarrow> nav_ref \<Rightarrow> collection_kind \<Rightarrow> sem_value list" where
  "native_nav S i n k =
     (case k of
        CKSet \<Rightarrow> ids_as_values (native_nav_ids S i n)
      | CKBag \<Rightarrow> map (\<lambda>l. SObject (nav_far n l))
                    (link_enumeration (native_nav_links S i n)))"

text \<open>Inheritance-aware class extent, read from the objects of S.\<close>

definition native_instances :: "'e class_model \<Rightarrow> snapshot \<Rightarrow> cname \<Rightarrow> oid set" where
  "native_instances M S c =
     obj_id ` {ob \<in> snap_objects S. subclass_of M (obj_class ob) c}"

definition native_scan :: "'e class_model \<Rightarrow> snapshot \<Rightarrow> cname \<Rightarrow> sem_value list" where
  "native_scan M S c = ids_as_values (native_instances M S c)"

text \<open>The violations of invariant I in snapshot S under the native reading.\<close>

definition native_ocl_violations :: "ocl_model \<Rightarrow> snapshot \<Rightarrow> ocl_invariant \<Rightarrow> oid set" where
  "native_ocl_violations M S I =
     {x \<in> native_instances M S (inv_context I).
        eval_ocl M (inv_context I) []
          (native_attr M S) (native_nav S) (native_scan M S)
          x [] (inv_body I) \<noteq> SBool True}"

lemma native_ocl_violations_as_source_violations:
  "native_ocl_violations M S I =
   ocl_source_violations M (native_attr M S) (native_nav S) (native_scan M S) I
     (native_instances M S (inv_context I))"
  unfolding native_ocl_violations_def ocl_source_violations_def by simp


subsection \<open>Uniqueness facts from snapshot conformance\<close>

lemma snapshot_conforms_unique_slot_keys:
  assumes "snapshot_conforms M S"
  shows "unique_by slot_key_of (snap_slots S)"
  using assms unfolding snapshot_conforms_def by blast

lemma snapshot_conforms_slot_wf:
  assumes "snapshot_conforms M S" "sl \<in> snap_slots S"
  shows "slot_wf M S sl"
  using assms unfolding snapshot_conforms_def by blast

lemma snapshot_conforms_required_slots:
  assumes "snapshot_conforms M S"
  shows "all_required_slots_present M S"
  using assms unfolding snapshot_conforms_def by blast

lemma object_of_id_unique:
  assumes SNAP: "snapshot_conforms M S"
      and OB: "ob \<in> snap_objects S" "obj_id ob = i"
  shows "object_of_id S i = ob"
proof -
  have U: "unique_by obj_id (snap_objects S)"
    using snapshot_conforms_unique_object_ids[OF SNAP] .
  show ?thesis
    unfolding object_of_id_def
  proof (rule some_equality)
    show "ob \<in> snap_objects S \<and> obj_id ob = i" using OB by simp
  next
    fix x assume "x \<in> snap_objects S \<and> obj_id x = i"
    then show "x = ob" using U OB unfolding unique_by_def by metis
  qed
qed

lemma the_slot_unique:
  assumes SNAP: "snapshot_conforms M S"
      and SL: "sl \<in> snap_slots S" "slot_object sl = i" "slot_attr sl = ak"
  shows "the_slot S i ak = sl"
proof -
  have U: "unique_by slot_key_of (snap_slots S)"
    using snapshot_conforms_unique_slot_keys[OF SNAP] .
  show ?thesis
    unfolding the_slot_def
  proof (rule the_equality)
    show "sl \<in> snap_slots S \<and> slot_key_of sl = (i, ak)"
      using SL by (simp add: slot_key_of_def)
  next
    fix x assume "x \<in> snap_slots S \<and> slot_key_of x = (i, ak)"
    then show "x = sl"
      using U SL unfolding unique_by_def slot_key_of_def by fastforce
  qed
qed

lemma slot_of_unique:
  assumes SNAP: "snapshot_conforms M S"
      and SL: "sl \<in> snap_slots S" "slot_object sl = i" "slot_attr sl = ak"
  shows "slot_of S i ak = sl"
proof -
  have U: "unique_by slot_key_of (snap_slots S)"
    using snapshot_conforms_unique_slot_keys[OF SNAP] .
  show ?thesis
    unfolding slot_of_def
  proof (rule some_equality)
    show "sl \<in> snap_slots S \<and> slot_object sl = i \<and> slot_attr sl = ak"
      using SL by simp
  next
    fix x assume "x \<in> snap_slots S \<and> slot_object x = i \<and> slot_attr x = ak"
    then show "x = sl"
      using U SL unfolding unique_by_def slot_key_of_def by fastforce
  qed
qed


subsection \<open>Slots of admitted snapshots are scalar and primitive\<close>

lemma primitive_value_to_pg:
  assumes "value_conforms M S (Primitive p) v"
  shows "\<exists>q. value_to_pg v = Some q \<and> pg_value_sem q = uml_value_sem v"
  using assms by (cases p; cases v; simp)

text \<open>
  For an applicable declared attribute, the snapshot contains exactly the slot
  the_slot S i ak, and its value list is either empty or a single primitive
  value that the builder can convert.  This uses all_required_slots_present,
  unique slot keys, slot_wf (multiplicity and value conformance) and
  builder_supported_model (primitive scalar attributes).
\<close>

lemma applicable_slot_shape:
  assumes SNAP: "snapshot_conforms M S"
      and SUP: "builder_supported_model M"
      and APP: "attr_applicable_at M S i ak"
  shows "the_slot S i ak \<in> snap_slots S \<and>
         slot_object (the_slot S i ak) = i \<and>
         slot_attr (the_slot S i ak) = ak \<and>
         (slot_values (the_slot S i ak) = [] \<or>
          (\<exists>v q. slot_values (the_slot S i ak) = [v] \<and>
                 value_to_pg v = Some q \<and> pg_value_sem q = uml_value_sem v))"
proof -
  obtain ob a where OB: "ob \<in> snap_objects S" "obj_id ob = i"
      and A: "a \<in> model_attributes M" "attr_key_of a = ak"
      and AP: "applicable_attribute M (obj_class ob) a"
    using APP unfolding attr_applicable_at_def by blast
  obtain sl where SL: "sl \<in> snap_slots S" "slot_object sl = i" "slot_attr sl = ak"
    using snapshot_conforms_required_slots[OF SNAP] OB A AP
    unfolding all_required_slots_present_def by blast
  have THE: "the_slot S i ak = sl"
    using the_slot_unique[OF SNAP SL] .
  obtain a' where A': "a' \<in> model_attributes M"
      and MULT: "multiplicity_holds (attr_mult a') (length (slot_values sl))"
      and VALS: "\<forall>v\<in>set (slot_values sl). value_conforms M S (attr_type a') v"
    using snapshot_conforms_slot_wf[OF SNAP SL(1)] unfolding slot_wf_def by blast
  obtain p where P: "attr_type a' = Primitive p" and SC: "scalar_upper (attr_mult a')"
    using SUP A' unfolding builder_supported_model_def primitive_scalar_attribute_def
    by blast
  have LEN: "length (slot_values sl) \<le> 1"
    using MULT SC unfolding multiplicity_holds_def
    by (auto split: upper_bound.splits)
  have SHAPE: "slot_values sl = [] \<or>
       (\<exists>v q. slot_values sl = [v] \<and> value_to_pg v = Some q \<and>
              pg_value_sem q = uml_value_sem v)"
  proof (cases "slot_values sl")
    case Nil then show ?thesis by simp
  next
    case (Cons v vs)
    with LEN have VS: "slot_values sl = [v]" by simp
    have "value_conforms M S (Primitive p) v" using VALS VS P by simp
    then show ?thesis using primitive_value_to_pg VS by blast
  qed
  show ?thesis using THE SL SHAPE by simp
qed


subsection \<open>Rule R3: generated node properties are the slot values\<close>

text \<open>
  On a declared attribute key, the property that build stores under
  sigma_attr_key is exactly determined by the slot.  The proof needs
  injectivity of sigma_attr_key on declared keys (so the key does not
  select a different attribute), sigma_attr_key \<noteq> sigma_id_key (so the key
  does not hit the identity property) and unique object identifiers.
\<close>

lemma build_node_property_declared_attr:
  assumes ADM: "build_admissible \<Sigma> M S"
      and DECL: "ak \<in> attr_key_of ` model_attributes M"
  shows "build_node_property \<Sigma> M S i (sigma_attr_key \<Sigma> ak) =
     (if attr_applicable_at M S i ak then
        (case scalar_value_of (slot_values (the_slot S i ak)) of
           None \<Rightarrow> None
         | Some v \<Rightarrow> value_to_pg v)
      else None)"
proof -
  have SNAP: "snapshot_conforms M S" and REP: "rep_spec_wf \<Sigma> M"
    using ADM unfolding build_admissible_def by blast+
  have INJ: "inj_on (sigma_attr_key \<Sigma>) (attr_key_of ` model_attributes M)"
    using REP unfolding rep_spec_wf_def by blast
  have NOT_ID: "sigma_attr_key \<Sigma> ak \<noteq> sigma_id_key \<Sigma>"
    using REP DECL unfolding rep_spec_wf_def by blast
  have KEY: "\<And>a. a \<in> model_attributes M \<Longrightarrow>
      sigma_attr_key \<Sigma> (attr_key_of a) = sigma_attr_key \<Sigma> ak \<longleftrightarrow> attr_key_of a = ak"
    using INJ DECL by (auto dest: inj_onD)
  show ?thesis
  proof (cases "i \<in> object_ids S")
    case False
    then have "\<not> attr_applicable_at M S i ak"
      unfolding attr_applicable_at_def object_ids_def by blast
    with False show ?thesis unfolding build_node_property_def by simp
  next
    case True
    then obtain ob where OB: "ob \<in> snap_objects S" "obj_id ob = i"
      unfolding object_ids_def by blast
    have OBJ: "object_of_id S i = ob" using object_of_id_unique[OF SNAP OB] .
    have APP_IFF: "applicable_attr_for_key \<Sigma> M S i (sigma_attr_key \<Sigma> ak) \<longleftrightarrow>
                   attr_applicable_at M S i ak"
    proof
      assume "applicable_attr_for_key \<Sigma> M S i (sigma_attr_key \<Sigma> ak)"
      then obtain a where "a \<in> model_attributes M"
          "sigma_attr_key \<Sigma> (attr_key_of a) = sigma_attr_key \<Sigma> ak"
          "applicable_attribute M (obj_class ob) a"
        unfolding applicable_attr_for_key_def OBJ by blast
      then show "attr_applicable_at M S i ak"
        using KEY OB unfolding attr_applicable_at_def by blast
    next
      assume "attr_applicable_at M S i ak"
      then obtain ob' a where OB': "ob' \<in> snap_objects S" "obj_id ob' = i"
          and A: "a \<in> model_attributes M" "attr_key_of a = ak"
          "applicable_attribute M (obj_class ob') a"
        unfolding attr_applicable_at_def by blast
      have "ob' = ob" using object_of_id_unique[OF SNAP OB'] OBJ by simp
      then show "applicable_attr_for_key \<Sigma> M S i (sigma_attr_key \<Sigma> ak)"
        unfolding applicable_attr_for_key_def OBJ using True A by blast
    qed
    show ?thesis
    proof (cases "attr_applicable_at M S i ak")
      case False
      then show ?thesis
        using True NOT_ID APP_IFF unfolding build_node_property_def by simp
    next
      case APP: True
      let ?P = "\<lambda>a. a \<in> model_attributes M \<and>
                    sigma_attr_key \<Sigma> (attr_key_of a) = sigma_attr_key \<Sigma> ak"
      obtain a0 where "a0 \<in> model_attributes M" "attr_key_of a0 = ak"
        using DECL by blast
      then have "?P a0" by simp
      then have "?P (attr_of_graph_key \<Sigma> M (sigma_attr_key \<Sigma> ak))"
        unfolding attr_of_graph_key_def by (rule someI)
      then have RES: "attr_key_of (attr_of_graph_key \<Sigma> M (sigma_attr_key \<Sigma> ak)) = ak"
        using KEY by blast
      have SLOT: "slot_of S i ak = the_slot S i ak"
        using applicable_slot_shape[OF SNAP _ APP] slot_of_unique[OF SNAP]
        using ADM unfolding build_admissible_def by blast
      show ?thesis
        using True NOT_ID APP APP_IFF RES SLOT
        unfolding build_node_property_def by (simp add: Let_def)
    qed
  qed
qed

text \<open>Rule R3 in thesis form: for an object ob, an attribute a applicable to
  its class and the slot sl of ob for a, the generated node carries under
  sigma_attr_key exactly the (converted) slot value, and no property if the
  slot is empty.\<close>

theorem build_attribute_property_is_slot_value:
  assumes ADM: "build_admissible \<Sigma> M S"
      and OB: "ob \<in> snap_objects S"
      and A: "a \<in> model_attributes M"
      and AP: "applicable_attribute M (obj_class ob) a"
      and SL: "sl \<in> snap_slots S" "slot_object sl = obj_id ob"
              "slot_attr sl = attr_key_of a"
  shows "(slot_values sl = [] \<and>
          pg_node_properties (build \<Sigma> M S) (obj_id ob)
            (sigma_attr_key \<Sigma> (attr_key_of a)) = None) \<or>
         (\<exists>v q. slot_values sl = [v] \<and> value_to_pg v = Some q \<and>
          pg_node_properties (build \<Sigma> M S) (obj_id ob)
            (sigma_attr_key \<Sigma> (attr_key_of a)) = Some q)"
proof -
  have SNAP: "snapshot_conforms M S" and SUP: "builder_supported_model M"
    using ADM unfolding build_admissible_def by blast+
  have APP: "attr_applicable_at M S (obj_id ob) (attr_key_of a)"
    unfolding attr_applicable_at_def using OB A AP by blast
  have THE: "the_slot S (obj_id ob) (attr_key_of a) = sl"
    using the_slot_unique[OF SNAP SL] .
  have SHAPE: "slot_values sl = [] \<or>
      (\<exists>v q. slot_values sl = [v] \<and> value_to_pg v = Some q \<and>
             pg_value_sem q = uml_value_sem v)"
    using applicable_slot_shape[OF SNAP SUP APP] THE by simp
  have PROP: "pg_node_properties (build \<Sigma> M S) (obj_id ob)
       (sigma_attr_key \<Sigma> (attr_key_of a)) =
     (case scalar_value_of (slot_values sl) of None \<Rightarrow> None | Some v \<Rightarrow> value_to_pg v)"
    using build_node_property_declared_attr[OF ADM, of "attr_key_of a" "obj_id ob"]
      A APP THE by simp
  show ?thesis using SHAPE PROP by auto
qed

text \<open>The Sigma-based attribute observation equals the native one on every
  declared attribute key (for every object identifier).\<close>

theorem snapshot_attr_observation_native:
  assumes ADM: "build_admissible \<Sigma> M S"
      and DECL: "ak \<in> attr_key_of ` model_attributes M"
  shows "snapshot_attr_observation \<Sigma> M S i ak = native_attr M S i ak"
proof (cases "attr_applicable_at M S i ak")
  case False
  then show ?thesis
    using build_node_property_declared_attr[OF ADM DECL]
    unfolding snapshot_attr_observation_def native_attr_def by simp
next
  case True
  have SNAP: "snapshot_conforms M S" and SUP: "builder_supported_model M"
    using ADM unfolding build_admissible_def by blast+
  have SHAPE: "slot_values (the_slot S i ak) = [] \<or>
      (\<exists>v q. slot_values (the_slot S i ak) = [v] \<and> value_to_pg v = Some q \<and>
             pg_value_sem q = uml_value_sem v)"
    using applicable_slot_shape[OF SNAP SUP True] by blast
  then show ?thesis
    using True build_node_property_declared_attr[OF ADM DECL]
    unfolding snapshot_attr_observation_def native_attr_def by auto
qed


subsection \<open>Navigation bridge\<close>

text \<open>
  On a declared association key, the Sigma-based link selection (by
  relationship type and physical direction) selects exactly the links of that
  association whose near end is i.  This needs injectivity of
  sigma_assoc_type on declared association names and link_wf (every link
  belongs to a declared association).
\<close>

lemma snapshot_nav_links_native:
  assumes SNAP: "snapshot_conforms M S"
      and REP: "rep_spec_wf \<Sigma> M"
      and DECL: "nav_assoc_key n \<in> assoc_names M"
  shows "snapshot_nav_links \<Sigma> S i n = native_nav_links S i n"
proof -
  have INJ: "inj_on (sigma_assoc_type \<Sigma>) (assoc_names M)"
    using REP unfolding rep_spec_wf_def by blast
  have TYPE: "\<And>l. l \<in> snap_links S \<Longrightarrow>
      sigma_assoc_type \<Sigma> (link_assoc l) = sigma_assoc_type \<Sigma> (nav_assoc_key n)
      \<longleftrightarrow> link_assoc l = nav_assoc_key n"
    using INJ DECL link_wf_assoc_name[OF snapshot_conforms_link_wf[OF SNAP]]
    by (auto dest: inj_onD)
  show ?thesis
  proof (cases "sigma_assoc_direction \<Sigma> (nav_assoc_key n)";
         cases "nav_direction n")
  qed (auto simp: snapshot_nav_links_def native_nav_links_def nav_near_def
         build_source_def build_target_def TYPE)
qed

lemma snapshot_nav_endpoint_native:
  assumes "link_assoc l = nav_assoc_key n"
  shows "snapshot_nav_endpoint \<Sigma> n l = nav_far n l"
  using assms
  by (cases "sigma_assoc_direction \<Sigma> (nav_assoc_key n)";
      cases "nav_direction n";
      simp add: snapshot_nav_endpoint_def nav_far_def build_source_def build_target_def)

theorem snapshot_nav_observation_native:
  assumes SNAP: "snapshot_conforms M S"
      and REP: "rep_spec_wf \<Sigma> M"
      and DECL: "nav_assoc_key n \<in> assoc_names M"
  shows "snapshot_nav_observation \<Sigma> S i n k = native_nav S i n k"
proof -
  have LINKS: "snapshot_nav_links \<Sigma> S i n = native_nav_links S i n"
    using snapshot_nav_links_native[OF SNAP REP DECL] .
  have ENDP: "\<And>l. l \<in> native_nav_links S i n \<Longrightarrow>
      snapshot_nav_endpoint \<Sigma> n l = nav_far n l"
    using snapshot_nav_endpoint_native unfolding native_nav_links_def by blast
  have FIN: "finite (native_nav_links S i n)"
    using snapshot_conforms_finite_links[OF SNAP]
    unfolding native_nav_links_def by simp
  have IDS: "snapshot_nav_ids \<Sigma> S i n = native_nav_ids S i n"
    unfolding snapshot_nav_ids_from_links native_nav_ids_def LINKS
    using ENDP by (rule image_cong[OF refl])
  have BAG: "snapshot_bag_nav_values \<Sigma> S i n =
      map (\<lambda>l. SObject (nav_far n l)) (link_enumeration (native_nav_links S i n))"
    unfolding snapshot_bag_nav_values_def LINKS
    using ENDP link_enumeration_correct[OF FIN] by simp
  show ?thesis
    unfolding snapshot_nav_observation_def native_nav_def
    using IDS BAG by (cases k) simp_all
qed


subsection \<open>Extent bridge\<close>

lemma native_instances_eq_snapshot_instance_ids:
  assumes SNAP: "snapshot_conforms M S"
  shows "snapshot_instance_ids M S c = native_instances M S c"
proof
  show "snapshot_instance_ids M S c \<subseteq> native_instances M S c"
  proof
    fix i assume "i \<in> snapshot_instance_ids M S c"
    then obtain ob where OB: "ob \<in> snap_objects S" "obj_id ob = i"
        and SUB: "subclass_of M (obj_class (object_of_id S i)) c"
      unfolding snapshot_instance_ids_def object_ids_def by blast
    have "object_of_id S i = ob" using object_of_id_unique[OF SNAP OB] .
    then have "ob \<in> {x \<in> snap_objects S. subclass_of M (obj_class x) c}"
      using OB SUB by simp
    then show "i \<in> native_instances M S c"
      unfolding native_instances_def using OB(2) by (metis image_eqI)
  qed
next
  show "native_instances M S c \<subseteq> snapshot_instance_ids M S c"
  proof
    fix i assume "i \<in> native_instances M S c"
    then obtain ob where OB: "ob \<in> snap_objects S" "obj_id ob = i"
        and SUB: "subclass_of M (obj_class ob) c"
      unfolding native_instances_def by blast
    have OBJ: "object_of_id S i = ob" using object_of_id_unique[OF SNAP OB] .
    have "i \<in> obj_id ` snap_objects S" using OB by (metis image_eqI)
    then show "i \<in> snapshot_instance_ids M S c"
      unfolding snapshot_instance_ids_def object_ids_def using OBJ SUB by simp
  qed
qed

text \<open>Uses injectivity of sigma_class_label (via snapshot_scan_ids_exact)
  and unique object identifiers.\<close>

theorem snapshot_scan_ids_native:
  assumes SNAP: "snapshot_conforms M S"
      and REP: "rep_spec_wf \<Sigma> M"
      and CLASS: "c \<in> class_names M"
  shows "snapshot_scan_ids \<Sigma> M S c = native_instances M S c"
  using snapshot_scan_ids_exact[OF REP CLASS]
        native_instances_eq_snapshot_instance_ids[OF SNAP] by simp

theorem snapshot_scan_observation_native:
  assumes SNAP: "snapshot_conforms M S"
      and REP: "rep_spec_wf \<Sigma> M"
      and CLASS: "c \<in> class_names M"
  shows "snapshot_scan_observation \<Sigma> M S c = native_scan M S c"
  unfolding snapshot_scan_observation_def native_scan_def
  using snapshot_scan_ids_native[OF SNAP REP CLASS] by simp


subsection \<open>Resolution only produces declared keys\<close>

lemma attribute_resolves_declared:
  assumes "attribute_resolves M c a"
  shows "resolved_attribute M c a \<in> model_attributes M"
proof -
  obtain d where D: "matching_attributes M c a = {d}"
    using assms unfolding attribute_resolves_def by (metis card_1_singletonE)
  then have "resolved_attribute M c a = d"
    unfolding resolved_attribute_def by simp
  moreover have "d \<in> model_attributes M"
    using D unfolding matching_attributes_def by blast
  ultimately show ?thesis by simp
qed

corollary attribute_resolves_declared_key:
  assumes "attribute_resolves M c a"
  shows "attr_key_of (resolved_attribute M c a) \<in> attr_key_of ` model_attributes M"
  using attribute_resolves_declared[OF assms] by blast

lemma navigation_resolves_declared:
  assumes "navigation_resolves M c r"
  shows "nav_assoc_key (resolved_navigation M c r) \<in> assoc_names M"
proof -
  obtain p where P: "navigation_candidates M c r = {p}"
    using assms unfolding navigation_resolves_def by (metis card_1_singletonE)
  then have THE: "(THE p. p \<in> navigation_candidates M c r) = p" by simp
  have "p \<in> navigation_candidates M c r" using P by simp
  then have A: "fst p \<in> model_associations M"
    unfolding navigation_candidates_def by auto
  have "nav_assoc_key (resolved_navigation M c r) = assoc_key (fst p)"
    unfolding resolved_navigation_def THE Let_def
    by (cases "snd p") simp_all
  then show ?thesis using A unfolding assoc_names_def by simp
qed


subsection \<open>Congruence of the direct OCL evaluator\<close>

text \<open>
  eval_ocl only consults the attribute observation at keys of declared
  attributes, the navigation observation at navigation references with a
  declared association key, and the extent observation at declared classes.
  Hence two observation triples that agree there give the same value.  No
  typing hypothesis is needed, because eval_ocl itself only reaches the
  observations behind successful resolution checks.
\<close>

theorem eval_ocl_observation_congruence:
  assumes ATTR: "\<And>i ak. ak \<in> attr_key_of ` model_attributes M \<Longrightarrow> A1 i ak = A2 i ak"
      and NAV: "\<And>i n k. nav_assoc_key n \<in> assoc_names M \<Longrightarrow> N1 i n k = N2 i n k"
      and SCAN: "\<And>c. c \<in> class_names M \<Longrightarrow> X1 c = X2 c"
  shows "eval_ocl M C \<Gamma> A1 N1 X1 s \<rho> e = eval_ocl M C \<Gamma> A2 N2 X2 s \<rho> e"
proof (induction e arbitrary: \<Gamma> \<rho>)
  case (OLet x e body)
  then show ?case by (simp split: option.splits)
next
  case (OIf c t f)
  then show ?case by (simp split: sem_value.split bool.split)
next
  case (OAttr e a)
  then show ?case
    using ATTR attribute_resolves_declared_key
    by (simp split: option.splits ocl_type.splits sem_value.splits)
next
  case (ONav e r)
  then show ?case
    using NAV navigation_resolves_declared
    by (simp add: Let_def split: option.splits ocl_type.splits sem_value.splits)
next
  case (OAllInstances c)
  then show ?case using SCAN by simp
next
  case (OSelect src x body)
  then show ?case by simp
next
  case (OReject src x body)
  then show ?case by simp
next
  case (OCollect src x body)
  then show ?case by simp
next
  case (OForAll src x body)
  then show ?case by simp
next
  case (OExists src x body)
  then show ?case by simp
qed simp_all


subsection \<open>The Sigma-based source semantics is the native one\<close>

theorem eval_ocl_snapshot_native:
  assumes ADM: "build_admissible \<Sigma> M S"
  shows "eval_ocl M C \<Gamma>
           (snapshot_attr_observation \<Sigma> M S)
           (snapshot_nav_observation \<Sigma> S)
           (snapshot_scan_observation \<Sigma> M S) s \<rho> e =
         eval_ocl M C \<Gamma> (native_attr M S) (native_nav S) (native_scan M S) s \<rho> e"
proof (rule eval_ocl_observation_congruence)
  have SNAP: "snapshot_conforms M S" and REP: "rep_spec_wf \<Sigma> M"
    using ADM unfolding build_admissible_def by blast+
  show "\<And>i ak. ak \<in> attr_key_of ` model_attributes M \<Longrightarrow>
          snapshot_attr_observation \<Sigma> M S i ak = native_attr M S i ak"
    using snapshot_attr_observation_native[OF ADM] .
  show "\<And>i n k. nav_assoc_key n \<in> assoc_names M \<Longrightarrow>
          snapshot_nav_observation \<Sigma> S i n k = native_nav S i n k"
    using snapshot_nav_observation_native[OF SNAP REP] .
  show "\<And>c. c \<in> class_names M \<Longrightarrow>
          snapshot_scan_observation \<Sigma> M S c = native_scan M S c"
    using snapshot_scan_observation_native[OF SNAP REP] .
qed

theorem snapshot_ocl_violations_native:
  assumes ADM: "build_admissible \<Sigma> M S"
      and CTX: "inv_context I \<in> class_names M"
  shows "snapshot_ocl_violations \<Sigma> M S I = native_ocl_violations M S I"
proof -
  have SNAP: "snapshot_conforms M S" and REP: "rep_spec_wf \<Sigma> M"
    using ADM unfolding build_admissible_def by blast+
  have CONTEXT: "snapshot_scan_ids \<Sigma> M S (inv_context I) =
                 native_instances M S (inv_context I)"
    using snapshot_scan_ids_native[OF SNAP REP CTX] .
  show ?thesis
    unfolding snapshot_ocl_violations_def ocl_source_violations_def
      native_ocl_violations_def CONTEXT eval_ocl_snapshot_native[OF ADM]
    by simp
qed


section \<open>End-to-end correctness against the snapshot-native source semantics\<close>

text \<open>
  In the statements below Sigma occurs only on the graph/query side (in
  build Sigma M S and in the compiled query).  The source side
  native_ocl_violations reads slots, links and objects of S directly.
\<close>

lemma compile_cypher_context_declared:
  assumes "compile_cypher \<Sigma> M I = Some cq"
  shows "inv_context I \<in> class_names M"
  using invariant_wf_context_declared[OF compile_cypher_success_implies_valid_ocl[OF assms]] .

theorem ocl_cypher_correct_independent:
  assumes ADMISSIBLE: "build_admissible \<Sigma> M S"
      and COMPILE: "compile_cypher \<Sigma> M I = Some cq"
  shows "cypher_result_ids (build \<Sigma> M S) cq = native_ocl_violations M S I"
proof -
  have "cypher_result_ids (build \<Sigma> M S) cq = snapshot_ocl_violations \<Sigma> M S I"
    using ocl_cypher_correct[OF ADMISSIBLE COMPILE] by blast
  also have "\<dots> = native_ocl_violations M S I"
    using snapshot_ocl_violations_native[OF ADMISSIBLE
            compile_cypher_context_declared[OF COMPILE]] .
  finally show ?thesis .
qed

text \<open>Per-object form: the generated Cypher predicate evaluated on the built
  graph agrees with the native OCL evaluation for every object id.\<close>

theorem ocl_cypher_invariant_value_independent:
  assumes ADMISSIBLE: "build_admissible \<Sigma> M S"
      and COMPILE: "compile_cypher \<Sigma> M I = Some cq"
  shows "eval_cy_expr
           (graph_attr_observation (build \<Sigma> M S))
           (cypher_graph_nav_observation (build \<Sigma> M S))
           (graph_scan_observation (build \<Sigma> M S))
           i [] (cy_predicate cq) =
         eval_ocl M (inv_context I) []
           (native_attr M S) (native_nav S) (native_scan M S)
           i [] (inv_body I)"
  using ocl_cypher_invariant_value[OF COMPILE, of S i]
        eval_ocl_snapshot_native[OF ADMISSIBLE]
  by simp

text \<open>Full package: structural graph soundness, the object/node bijection,
  the violating Cypher rows, and the returned identifiers, all related to the
  native source semantics.\<close>

corollary ocl_cypher_correct_independent_full:
  assumes ADMISSIBLE: "build_admissible \<Sigma> M S"
      and COMPILE: "compile_cypher \<Sigma> M I = Some cq"
  shows "graph_conforms MM_Graph (build \<Sigma> M S) \<and>
         bij_betw obj_id (snap_objects S) (pg_nodes (build \<Sigma> M S)) \<and>
         cypher_violations
           (graph_attr_observation (build \<Sigma> M S))
           (cypher_graph_nav_observation (build \<Sigma> M S))
           (graph_scan_observation (build \<Sigma> M S))
           cq (cypher_graph_context_ids (build \<Sigma> M S) cq) =
         native_ocl_violations M S I \<and>
         cypher_result_ids (build \<Sigma> M S) cq = native_ocl_violations M S I"
proof -
  have NATIVE: "snapshot_ocl_violations \<Sigma> M S I = native_ocl_violations M S I"
    using snapshot_ocl_violations_native[OF ADMISSIBLE
            compile_cypher_context_declared[OF COMPILE]] .
  show ?thesis
    using ocl_cypher_correct[OF ADMISSIBLE COMPILE] NATIVE by simp
qed

text \<open>Query-level analogue of transformation_correct.\<close>

theorem transformation_correct_independent:
  assumes ADMISSIBLE: "build_admissible \<Sigma> M S"
      and COMPILE: "compile_invariant \<Sigma> M I = Some q"
  shows "build_semantics.query_violations
           TYPE(ocl_expr) \<Sigma> M S q
           (target_context_ids \<Sigma> (build \<Sigma> M S) q) =
         native_ocl_violations M S I"
proof -
  obtain CI where F: "front M I = Some CI"
      and EQ: "build_semantics.query_violations
                 TYPE(ocl_expr) \<Sigma> M S q
                 (target_context_ids \<Sigma> (build \<Sigma> M S) q) =
               build_semantics.ocl_violations
                 TYPE(ocl_expr) \<Sigma> M S M I (source_context_ids \<Sigma> M S CI)"
    using transformation_correct[OF ADMISSIBLE COMPILE] by blast
  have CTX: "inv_context I \<in> class_names M"
    using invariant_wf_context_declared[OF compile_success_invariant_wf[OF COMPILE]] .
  show ?thesis
    using EQ snapshot_direct_violations_agree[OF F]
          snapshot_ocl_violations_native[OF ADMISSIBLE CTX]
    by simp
qed

end
