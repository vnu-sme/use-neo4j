theory JavaRules
  imports TaggedRealization
begin

section \<open>The former Java rules (J1) and (J2), and why they differed from USE\<close>

text \<open>
  tr uses the USE semantics in two places where the Java realizer, before
  the fix made after this formalization, did not:

  (J1) realizeQuantifier: when no predicate is decisive and some predicate is
       bottom, Java returns bottom; tr returns false.
  (J2) includes/excludes/count on a bottom collection: Java returns bottom
       (guarded(isBottom(src), ...)); tr returns false/false/0.

  Below, java_quantifier and java_binop are those former Java rules, written
  in the same Cypher fragment.  The lemmas evaluate both versions with
  cx_eval (Cypher semantics, not OCL semantics) on small inputs and show
  that, under negation, the validation WHERE clause gives a different
  verdict.  These are expression-level counterexamples: an invariant whose
  body reaches such a value (an iterator predicate that is undefined for
  some element, or an undefined collection under not) gets a different
  verdict with the Java rules than with tr and USE.
\<close>

definition java_quantifier :: "bool \<Rightarrow> vname \<Rightarrow> cx_expr \<Rightarrow> cx_expr \<Rightarrow> cx_expr" where
  "java_quantifier ex x src pred =
     bind ''_fold''
       (bind ''_fi'' src
          (XMap [(''predicates'', XComp x (itemsX (XVar ''_fi'')) (XBool True) pred),
                 (kBot, XProp (XVar ''_fi'') kBot)]))
       (bind ''_preds'' (XProp (XVar ''_fold'') ''predicates'')
          (XCase [(XProp (XVar ''_fold'') kBot, botS OTBool),
                  (XAny ''_p'' (XVar ''_preds'') (defB (XVar ''_p'') ex),
                   tagS OTBool (XBool ex)),
                  (XAny ''_q'' (XVar ''_preds'') (isB (XVar ''_q'')),
                   botS OTBool)]
             (tagS OTBool (XBool (\<not> ex)))))"

fun java_binop :: "ocl_binop \<Rightarrow> cx_expr" where
  "java_binop BCount = guarded (isB L) OTInt (countA (itemsX L) R)"
| "java_binop BIncludes = guarded (isB L) OTBool (containsA (itemsX L) R)"
| "java_binop BExcludes = guarded (isB L) OTBool (XNot (containsA (itemsX L) R))"
| "java_binop _ = XNull"

text \<open>The two quantifier rules are different Cypher expressions.\<close>

lemma java_quantifier_neq: "java_quantifier ex x src pred \<noteq> quantifier ex x src pred"
  by (simp add: java_quantifier_def quantifier_def bind_def botS_def tagS_def)

text \<open>The validation WHERE clause of tagged_query, as a function of the body
  value: true means the row is reported as a violation.\<close>

definition whereX :: cx_expr where
  "whereX = XBin XOr (XBin XEq (XProp (XVar ''body'') kBot) (XBool True))
                     (XBin XEq (XProp (XVar ''body'') kVal) (XBool False))"

lemma whereX_is_tagged_query_where: "xq_where (tagged_query \<Sigma> M I) = whereX"
  by (simp add: tagged_query_def whereX_def)

definition verdict ::
  "(cy_val multiset \<Rightarrow> cy_val list) \<Rightarrow> (oid, 'e) property_graph \<Rightarrow>
   (vname \<times> cy_val) list \<Rightarrow> cx_expr \<Rightarrow> cy_val option" where
  "verdict \<omega> G \<sigma> e =
     (case cx_eval \<omega> G \<sigma> e of
        None \<Rightarrow> None
      | Some b \<Rightarrow> cx_eval \<omega> G [(''body'', b)] whereX)"


subsection \<open>(J1): not (Set{1}->exists(x | undefined))\<close>

text \<open>USE: the predicate is undefined, so exists is false (Semantics.thy,
  sem_exists_undefined_predicate) and the negation is true: no violation.\<close>

abbreviation one_set :: cx_expr where
  "one_set \<equiv> tagC (OTSet OTInt) (XList [tagS OTInt (XInt 1)]) (XBool False)"

lemma use_side_J1:
  "sem_unary UNot (sem_exists [SInt 1] (\<lambda>_. SUndefined)) = SBool True"
  by simp

lemma tr_J1_no_violation:
  "verdict \<omega> G \<sigma> (tr_unary UNot OTBool (quantifier True ''vx'' one_set (botS OTBool))) =
   Some (CVBool False)"
  by (simp add: verdict_def whereX_def quantifier_def bind_def tagC_def tagS_def botS_def
                isB_def pay_def defB_def itemsX_def guarded_def botX_def cy_and_def cy_or_def
                cy_any_def cy_preds_def)

lemma java_J1_reports_violation:
  "verdict \<omega> G \<sigma> (tr_unary UNot OTBool (java_quantifier True ''vx'' one_set (botS OTBool))) =
   Some (CVBool True)"
  by (simp add: verdict_def whereX_def java_quantifier_def bind_def tagC_def tagS_def botS_def
                isB_def pay_def defB_def itemsX_def guarded_def botX_def cy_and_def cy_or_def
                cy_any_def cy_preds_def)


subsection \<open>(J2): not (undefined->excludes(1))\<close>

text \<open>USE: excludes on an undefined collection is false
  (use_bottom_collection_observation_contract), so the negation is true: no
  violation.\<close>

lemma use_side_J2:
  "sem_unary UNot (sem_binary BExcludes SUndefined (SInt 1)) = SBool True"
  by simp

abbreviation bot_set :: cx_expr where
  "bot_set \<equiv> botX (OTSet OTInt)"

lemma tr_J2_no_violation:
  "verdict \<omega> G \<sigma>
     (tr_unary UNot OTBool (bindPair bot_set (tagS OTInt (XInt 1))
        (tr_binop BExcludes (OTSet OTInt) OTInt))) =
   Some (CVBool False)"
  by (simp add: verdict_def whereX_def bindPair_def bind_def tagC_def tagS_def botS_def botX_def
                isB_def pay_def itemsX_def guarded_def containsA_def atomicEq_def
                cy_and_def cy_or_def cy_any_def cy_preds_def)

lemma java_J2_reports_violation:
  "verdict \<omega> G \<sigma>
     (tr_unary UNot OTBool (bindPair bot_set (tagS OTInt (XInt 1)) (java_binop BExcludes))) =
   Some (CVBool True)"
  by (simp add: verdict_def whereX_def bindPair_def bind_def tagC_def tagS_def botS_def botX_def
                isB_def pay_def itemsX_def guarded_def containsA_def atomicEq_def
                cy_and_def cy_or_def cy_any_def cy_preds_def)

end
