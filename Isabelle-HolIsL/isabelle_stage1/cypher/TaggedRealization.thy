theory TaggedRealization
  imports CypherNull
begin

section \<open>The tagged realization of OCL into Cypher\<close>

text \<open>
  The Java realizer (ocl2cypher, package cypher: Realization,
  ScalarRealization, CollectionRealization, NavigationRealization,
  CypherArtifacts) never lets a Cypher null stand for an OCL value.  Every
  OCL value is carried by a map:

    scalar      {__oclBottom: b, __oclType: tag, __oclValue: payload}
    collection  {__oclBottom: b, __oclKind: 'SET'|'BAG', __oclType: tag,
                 __oclItems: [tagged elements]}

  An OCL undefined value is a map with __oclBottom = true (and payload null).
  Each operator is realized by Cypher CASE/comprehension code over these
  maps.  The function tr below reproduces those rules, rule by rule, as
  expressions of the Cypher fragment of CypherNull, so that their meaning is
  given by Cypher's own semantics (cx_eval), not by the OCL semantics.

  Differences from the Java text, all listed here:

  (J1) USE semantics of forAll/exists.  USE evaluates an undefined iterator
       predicate as false (ExpQuery.evalExistsOrForAll0).  Java's
       realizeQuantifier returned bottom when some predicate was bottom and
       none was decisive; tr returns false there (third WHEN of the CASE).
  (J2) USE semantics of includes/excludes/count on an undefined collection:
       USE returns false/false/0 (StandardOperationsCollection).  Java
       returned bottom (guarded(isBottom(src), ...)); tr returns
       false/false/0.
  Both were found by this formalization and have since been fixed in the
  Java realizer (CollectionRealization.realizeQuantifier and
  realizeMembership, ScalarRealization.collectionCount, helper
  CypherArtifacts.defaultedWhenBottom), which now generates exactly the
  CASE layouts of quantifier and tr_binop below; the regression test is
  UndefinedPredicateAndSourceAlignmentTest.
  (J3) To-one navigation collects the target ids with RETURN DISTINCT; Java
       omits DISTINCT.  For a snapshot satisfying its multiplicities (at most
       one link) the two coincide.
  (J4) Graph shape: patterns use the shape of build (class labels, node
       properties, one relationship per link) rather than the physical
       Neo4j encoding (InstanceOf/Extends, AttributeValue slot nodes).
       In particular Java reads an attribute from a text slot
       {state, type, codec, payload} and decodes it with toInteger,
       toFloat or = 'true'; that decoding (where decimal-to-double rounding
       happens) is not modelled: node properties hold typed values.  The
       expression-level encoding (tags, CASE, comprehensions, any/all,
       COLLECT subqueries) is the Java one.
  (J5) Inlining heuristics are not reproduced: every intermediate value is
       bound with head([x IN [v] | body]) (Java's bindOnce), source plans
       are always materialized (no plan fusion), and generated names are
       fixed per rule instead of drawn from a fresh-name supply.  OCL
       variable x is the Cypher variable ''v'' @ x; all generated names
       begin with an underscore, so they never capture an OCL variable or
       self.
  (J6) Numeric coercion: Java's front end inserts toFloat for an Integer
       operand of a mixed Integer/Real <, <=, >, >=, +, -, *; tr coerces only
       for = and <>.  Cypher promotes mixed integer/float operands of those
       operators itself, so the results coincide (binop_cmp, binop_arith).
  (J7) Certificates: Java rejects an expression without an INT64 range or
       exact-binary64 certificate (R_NUMERIC_CAPABILITY,
       R-REAL-EXACT-UNSUPPORTED) and folds div/mod to a literal when the
       certificate fixes its value.  tagged_compile has no certificates
       (numbers are unbounded, see CypherNull) and always emits the
       operation, so it accepts every invariant Java accepts, and more.
  Also: DISTINCT is HOL equality of values; it is only applied to string
  ids and to tagged maps of them, where it agrees with Cypher equivalence.

  JavaRules.thy shows that the former Java rules for (J1) and (J2) were real
  differences: under negation they give a different verdict from USE.
\<close>

subsection \<open>Tag vocabulary\<close>

abbreviation kBot :: string where "kBot \<equiv> ''__oclBottom''"
abbreviation kType :: string where "kType \<equiv> ''__oclType''"
abbreviation kVal :: string where "kVal \<equiv> ''__oclValue''"
abbreviation kKind :: string where "kKind \<equiv> ''__oclKind''"
abbreviation kItems :: string where "kItems \<equiv> ''__oclItems''"

fun type_tag :: "ocl_type \<Rightarrow> string" where
  "type_tag OTBool = ''Boolean3''"
| "type_tag OTInt = ''Integer''"
| "type_tag OTReal = ''Real''"
| "type_tag OTString = ''String''"
| "type_tag (OTObject c) = ''Class:'' @ c"
| "type_tag (OTSet t) = ''Set<'' @ type_tag t @ ''>''"
| "type_tag (OTBag t) = ''Bag<'' @ type_tag t @ ''>''"

fun kind_tag :: "ocl_type \<Rightarrow> string" where
  "kind_tag (OTSet _) = ''SET''"
| "kind_tag _ = ''BAG''"

fun elem_type :: "ocl_type \<Rightarrow> ocl_type" where
  "elem_type (OTSet t) = t"
| "elem_type (OTBag t) = t"
| "elem_type t = t"

text \<open>Expression builders (CypherArtifacts).\<close>

definition tagS :: "ocl_type \<Rightarrow> cx_expr \<Rightarrow> cx_expr" where
  "tagS T p = XMap [(kBot, XBool False), (kType, XStr (type_tag T)), (kVal, p)]"

definition botS :: "ocl_type \<Rightarrow> cx_expr" where
  "botS T = XMap [(kBot, XBool True), (kType, XStr (type_tag T)), (kVal, XNull)]"

definition tagC :: "ocl_type \<Rightarrow> cx_expr \<Rightarrow> cx_expr \<Rightarrow> cx_expr" where
  "tagC T its wb =
     XMap [(kBot, wb), (kKind, XStr (kind_tag T)),
           (kType, XCase [(wb, XStr (type_tag T))] (XStr (type_tag (elem_type T)))),
           (kItems, its)]"

definition botX :: "ocl_type \<Rightarrow> cx_expr" where
  "botX T = (if is_collection_type T then tagC T (XList []) (XBool True) else botS T)"

definition isB :: "cx_expr \<Rightarrow> cx_expr" where
  "isB e = XBin XEq (XProp e kBot) (XBool True)"

definition pay :: "cx_expr \<Rightarrow> cx_expr" where
  "pay e = XProp e kVal"

definition itemsX :: "cx_expr \<Rightarrow> cx_expr" where
  "itemsX e = XProp e kItems"

definition guarded :: "cx_expr \<Rightarrow> ocl_type \<Rightarrow> cx_expr \<Rightarrow> cx_expr" where
  "guarded c T p = XCase [(c, botX T)] (tagS T p)"

definition anyB :: "cx_expr \<Rightarrow> cx_expr \<Rightarrow> cx_expr" where
  "anyB l r = XBin XOr (isB l) (isB r)"

definition defB :: "cx_expr \<Rightarrow> bool \<Rightarrow> cx_expr" where
  "defB v b = XBin XAnd (XNot (isB v)) (XBin XEq (pay v) (XBool b))"

text \<open>Java's bindOnce: head([x IN [v] | body]).\<close>

definition bind :: "vname \<Rightarrow> cx_expr \<Rightarrow> cx_expr \<Rightarrow> cx_expr" where
  "bind x v b = XFun FHead (XComp x (XList [v]) (XBool True) b)"

definition bindPair :: "cx_expr \<Rightarrow> cx_expr \<Rightarrow> cx_expr \<Rightarrow> cx_expr" where
  "bindPair a b body = bind ''_l'' a (bind ''_r'' b body)"

abbreviation L :: cx_expr where "L \<equiv> XVar ''_l''"
abbreviation R :: cx_expr where "R \<equiv> XVar ''_r''"

text \<open>atomicTaggedEqual: same type tag, and both bottom or both defined with
  equal payloads.\<close>

definition atomicEq :: "cx_expr \<Rightarrow> cx_expr \<Rightarrow> cx_expr" where
  "atomicEq l r =
     XBin XAnd (XBin XEq (XProp l kType) (XProp r kType))
       (XBin XOr (XBin XAnd (isB l) (isB r))
          (XBin XAnd (XBin XAnd (XNot (isB l)) (XNot (isB r)))
             (XBin XEq (pay l) (pay r))))"

definition containsA :: "cx_expr \<Rightarrow> cx_expr \<Rightarrow> cx_expr" where
  "containsA its s = XAny ''_cand'' its (atomicEq (XVar ''_cand'') s)"

definition countA :: "cx_expr \<Rightarrow> cx_expr \<Rightarrow> cx_expr" where
  "countA its s =
     XFun FSize (XComp ''_cand'' its (atomicEq (XVar ''_cand'') s) (XVar ''_cand''))"

definition vn :: "vname \<Rightarrow> vname" where
  "vn x = ''v'' @ x"

text \<open>Coercion Integer to Real (realizeCoerce, INTEGER_TO_REAL).\<close>

definition coerce :: "ocl_type \<Rightarrow> ocl_type \<Rightarrow> cx_expr \<Rightarrow> cx_expr" where
  "coerce S T e =
     (if S = OTInt \<and> T = OTReal then
        bind ''_k'' e (guarded (isB (XVar ''_k'')) OTReal (XFun FToFloat (pay (XVar ''_k''))))
      else e)"

text \<open>Plans and materialization (CollectionRealization).\<close>

definition materialize :: "ocl_type \<Rightarrow> cx_expr \<Rightarrow> cx_expr" where
  "materialize T e =
     bind ''_mp'' e
       (XCase [(XProp (XVar ''_mp'') kBot, botX T)]
          (tagC T (itemsX (XVar ''_mp'')) (XBool False)))"

definition fromColl :: "cx_expr \<Rightarrow> cx_expr" where
  "fromColl s =
     bind ''_cs'' s (XMap [(kItems, itemsX (XVar ''_cs'')), (kBot, isB (XVar ''_cs''))])"

fun keepX :: "bool \<Rightarrow> cx_expr \<Rightarrow> cx_expr" where
  "keepX True p = defB p True"
| "keepX False p =
     XBin XOr (XBin XEq (XProp p kBot) (XBool True)) (XBin XEq (XProp p kVal) (XBool False))"

definition filterPlan :: "bool \<Rightarrow> vname \<Rightarrow> cx_expr \<Rightarrow> cx_expr \<Rightarrow> cx_expr" where
  "filterPlan sel x src pred =
     bind ''_fp'' src
       (bind ''_rows''
          (XComp x (itemsX (XVar ''_fp'')) (XBool True)
             (bind ''_pr'' pred (XMap [(''item'', XVar x), (''predicate'', XVar ''_pr'')])))
          (XMap [(kItems, XComp ''_row'' (XVar ''_rows'')
                            (keepX sel (XProp (XVar ''_row'') ''predicate''))
                            (XProp (XVar ''_row'') ''item'')),
                 (kBot, XProp (XVar ''_fp'') kBot)]))"

definition collectPlan :: "vname \<Rightarrow> cx_expr \<Rightarrow> cx_expr \<Rightarrow> cx_expr" where
  "collectPlan x src body =
     bind ''_fp'' src
       (XMap [(kItems, XComp x (itemsX (XVar ''_fp'')) (XBool True) body),
              (kBot, XProp (XVar ''_fp'') kBot)])"

text \<open>realizeQuantifier, with the USE correction (J1) in the third branch.\<close>

definition quantifier :: "bool \<Rightarrow> vname \<Rightarrow> cx_expr \<Rightarrow> cx_expr \<Rightarrow> cx_expr" where
  "quantifier ex x src pred =
     bind ''_fold''
       (bind ''_fi'' src
          (XMap [(''predicates'', XComp x (itemsX (XVar ''_fi'')) (XBool True) pred),
                 (kBot, XProp (XVar ''_fi'') kBot)]))
       (bind ''_preds'' (XProp (XVar ''_fold'') ''predicates'')
          (XCase [(XProp (XVar ''_fold'') kBot, botS OTBool),
                  (XAny ''_p'' (XVar ''_preds'') (defB (XVar ''_p'') ex),
                   tagS OTBool (XBool ex)),
                  (XAny ''_q'' (XVar ''_preds'') (isB (XVar ''_q'')),
                   tagS OTBool (XBool False))]
             (tagS OTBool (XBool (\<not> ex)))))"

subsection \<open>Operators (ScalarRealization)\<close>

primrec tr_unary :: "ocl_unop \<Rightarrow> ocl_type \<Rightarrow> cx_expr \<Rightarrow> cx_expr" where
  "tr_unary UNot S u = guarded (isB u) OTBool (XNot (pay u))"
| "tr_unary UNeg S u = guarded (isB u) S (XNeg (pay u))"
| "tr_unary UIsUndefined S u = tagS OTBool (isB u)"
| "tr_unary USize S u = guarded (isB u) OTInt (XFun FSize (itemsX u))"
| "tr_unary UIsEmpty S u =
     guarded (isB u) OTBool (XBin XEq (XFun FSize (itemsX u)) (XInt 0))"
| "tr_unary UNotEmpty S u =
     guarded (isB u) OTBool (XBin XGt (XFun FSize (itemsX u)) (XInt 0))"
| "tr_unary USum S u =
     guarded (XBin XOr (isB u)
                (XAny ''_si'' (itemsX u) (XBin XEq (XProp (XVar ''_si'') kBot) (XBool True))))
       OTInt
       (XReduce ''_acc'' (XInt 0) ''_si'' (itemsX u)
          (XBin XAdd (XVar ''_acc'') (XProp (XVar ''_si'') kVal)))"

definition eqS :: "bool \<Rightarrow> cx_expr" where
  "eqS neg =
     XCase [(XBin XAnd (isB L) (isB R), tagS OTBool (XBool (\<not> neg))),
            (XBin XXor (isB L) (isB R), tagS OTBool (XBool neg))]
       (tagS OTBool (if neg then XNot (atomicEq L R) else atomicEq L R))"

definition collEq :: "ocl_type \<Rightarrow> cx_expr" where
  "collEq T =
     (case T of
        OTSet _ \<Rightarrow>
          XBin XAnd
            (XAll ''_lm'' (itemsX L) (containsA (itemsX R) (XVar ''_lm'')))
            (XAll ''_rm'' (itemsX R) (containsA (itemsX L) (XVar ''_rm'')))
      | _ \<Rightarrow>
          XBin XAnd
            (XBin XEq (XFun FSize (itemsX L)) (XFun FSize (itemsX R)))
            (XAll ''_bm'' (itemsX L)
               (XBin XEq (countA (itemsX L) (XVar ''_bm'')) (countA (itemsX R) (XVar ''_bm'')))))"

definition eqC :: "ocl_type \<Rightarrow> bool \<Rightarrow> cx_expr" where
  "eqC T neg =
     XCase [(XBin XAnd (isB L) (isB R), tagS OTBool (XBool (\<not> neg))),
            (XBin XXor (isB L) (isB R), tagS OTBool (XBool neg))]
       (tagS OTBool (if neg then XNot (collEq T) else collEq T))"

definition num_join :: "ocl_type \<Rightarrow> ocl_type \<Rightarrow> ocl_type" where
  "num_join a b = (if a = b then a else OTReal)"

definition divGuard :: cx_expr where
  "divGuard = XBin XOr (XBin XOr (isB L) (isB R)) (XBin XEq (pay R) (XInt 0))"

definition divisor :: cx_expr where
  "divisor = XCase [(XBin XEq (pay R) (XInt 0), XInt 1)] (pay R)"

primrec tr_binop :: "ocl_binop \<Rightarrow> ocl_type \<Rightarrow> ocl_type \<Rightarrow> cx_expr" where
  "tr_binop BAnd ta tb =
     XCase [(XBin XOr (defB L False) (defB R False), tagS OTBool (XBool False)),
            (anyB L R, botS OTBool)]
       (tagS OTBool (XBin XAnd (pay L) (pay R)))"
| "tr_binop BOr ta tb =
     XCase [(XBin XOr (defB L True) (defB R True), tagS OTBool (XBool True)),
            (anyB L R, botS OTBool)]
       (tagS OTBool (XBin XOr (pay L) (pay R)))"
| "tr_binop BXor ta tb = guarded (anyB L R) OTBool (XBin XXor (pay L) (pay R))"
| "tr_binop BImplies ta tb =
     XCase [(XBin XOr (defB L False) (defB R True), tagS OTBool (XBool True)),
            (XBin XOr (isB L) (isB R), botS OTBool)]
       (tagS OTBool (XBin XOr (XNot (pay L)) (pay R)))"
| "tr_binop BEq ta tb = (if is_collection_type ta then eqC ta False else eqS False)"
| "tr_binop BNeq ta tb = (if is_collection_type ta then eqC ta True else eqS True)"
| "tr_binop BCount ta tb =
     XCase [(isB L, tagS OTInt (XInt 0))] (tagS OTInt (countA (itemsX L) R))"
| "tr_binop BIncludes ta tb =
     XCase [(isB L, tagS OTBool (XBool False))] (tagS OTBool (containsA (itemsX L) R))"
| "tr_binop BExcludes ta tb =
     XCase [(isB L, tagS OTBool (XBool False))]
       (tagS OTBool (XNot (containsA (itemsX L) R)))"
| "tr_binop BLt ta tb = guarded (anyB L R) OTBool (XBin XLt (pay L) (pay R))"
| "tr_binop BLe ta tb = guarded (anyB L R) OTBool (XBin XLe (pay L) (pay R))"
| "tr_binop BGt ta tb = guarded (anyB L R) OTBool (XBin XGt (pay L) (pay R))"
| "tr_binop BGe ta tb = guarded (anyB L R) OTBool (XBin XGe (pay L) (pay R))"
| "tr_binop BAdd ta tb = guarded (anyB L R) (num_join ta tb) (XBin XAdd (pay L) (pay R))"
| "tr_binop BSub ta tb = guarded (anyB L R) (num_join ta tb) (XBin XSub (pay L) (pay R))"
| "tr_binop BMul ta tb = guarded (anyB L R) (num_join ta tb) (XBin XMul (pay L) (pay R))"
| "tr_binop BIntDiv ta tb =
     guarded divGuard OTInt (XFun FToInteger (XBin XDiv (pay L) divisor))"
| "tr_binop BIntMod ta tb = guarded divGuard OTInt (XBin XMod (pay L) divisor)"

text \<open>Operand coercion: only equality between an Integer and a Real needs
  one, because the type tags are compared; Cypher compares and computes with
  mixed integer/float operands natively.\<close>

definition operand_type :: "ocl_binop \<Rightarrow> ocl_type \<Rightarrow> ocl_type \<Rightarrow> ocl_type" where
  "operand_type op ta tb =
     (if op \<in> {BEq, BNeq} \<and> is_numeric_type ta \<and> is_numeric_type tb
      then num_join ta tb else ta)"

definition coerced_type :: "ocl_type \<Rightarrow> ocl_type \<Rightarrow> ocl_type" where
  "coerced_type S T = (if S = OTInt \<and> T = OTReal then OTReal else S)"

definition nav_dir :: "rep_spec \<Rightarrow> nav_ref \<Rightarrow> cy_traversal" where
  "nav_dir \<Sigma> n =
     realize_direction
       (physical_traversal (sigma_assoc_direction \<Sigma> (nav_assoc_key n)) (nav_direction n))"

definition tagObj :: "rep_spec \<Rightarrow> cname \<Rightarrow> vname \<Rightarrow> cx_expr" where
  "tagObj \<Sigma> D v = tagS (OTObject D) (XProp (XVar v) (sigma_id_key \<Sigma>))"

subsection \<open>The realization function\<close>

primrec tr :: "rep_spec \<Rightarrow> ocl_model \<Rightarrow> cname \<Rightarrow> type_env \<Rightarrow> ocl_expr \<Rightarrow> cx_expr" where
  "tr \<Sigma> M C \<Gamma> (OBool b) = tagS OTBool (XBool b)"
| "tr \<Sigma> M C \<Gamma> (OInt i) = tagS OTInt (XInt i)"
| "tr \<Sigma> M C \<Gamma> (OReal r) = tagS OTReal (XFloat r)"
| "tr \<Sigma> M C \<Gamma> (OString s) = tagS OTString (XStr s)"
| "tr \<Sigma> M C \<Gamma> OSelf = tagObj \<Sigma> C ''self''"
| "tr \<Sigma> M C \<Gamma> (OVar x) = XVar (vn x)"
| "tr \<Sigma> M C \<Gamma> (OLet x e b) =
     (case infer_type M C \<Gamma> e of
        Some t \<Rightarrow> bind (vn x) (tr \<Sigma> M C \<Gamma> e) (tr \<Sigma> M C ((x, t) # \<Gamma>) b)
      | None \<Rightarrow> XNull)"
| "tr \<Sigma> M C \<Gamma> (OIf c t f) =
     (case (infer_type M C \<Gamma> t, infer_type M C \<Gamma> f) of
        (Some tt, Some tf) \<Rightarrow>
          (case branch_join tt tf of
             Some T \<Rightarrow>
               bind ''_ic'' (tr \<Sigma> M C \<Gamma> c)
                 (XCase [(isB (XVar ''_ic''), botX T),
                         (XBin XEq (pay (XVar ''_ic'')) (XBool True),
                          coerce tt T (tr \<Sigma> M C \<Gamma> t))]
                    (coerce tf T (tr \<Sigma> M C \<Gamma> f)))
           | None \<Rightarrow> XNull)
      | _ \<Rightarrow> XNull)"
| "tr \<Sigma> M C \<Gamma> (OAttr e a) =
     (case infer_type M C \<Gamma> e of
        Some (OTObject c) \<Rightarrow>
          (let d = resolved_attribute M c a;
               T = ocl_type_of_model_type (attr_type d);
               k = sigma_attr_key \<Sigma> (attr_key_of d)
           in bind ''_as'' (tr \<Sigma> M C \<Gamma> e)
                (bind ''_slots''
                   (XCollectKey ''_o'' (sigma_id_key \<Sigma>) (pay (XVar ''_as''))
                      (XProp (XVar ''_o'') k))
                   (bind ''_slot'' (XFun FHead (XVar ''_slots''))
                      (XCase [(isB (XVar ''_as''), botX T),
                              (XBin XAnd (XBin XEq (XFun FSize (XVar ''_slots'')) (XInt 1))
                                         (XNot (XIsNull (XVar ''_slot''))),
                               tagS T (XVar ''_slot''))]
                         (botX T)))))
      | _ \<Rightarrow> XNull)"
| "tr \<Sigma> M C \<Gamma> (ONav e r) =
     (case infer_type M C \<Gamma> e of
        Some (OTObject c) \<Rightarrow>
          (let n = resolved_navigation M c r;
               D = nav_target_class n;
               rt = sigma_assoc_type \<Sigma> (nav_assoc_key n);
               d = nav_dir \<Sigma> n;
               idk = sigma_id_key \<Sigma>
           in if upper_is_one (nav_target_mult n) then
                bind ''_ns'' (tr \<Sigma> M C \<Gamma> e)
                  (bind ''_nm''
                     (XCollectHop ''_o'' idk (pay (XVar ''_ns'')) rt d ''_t'' True
                        (XProp (XVar ''_t'') idk))
                     (XCase [(isB (XVar ''_ns''), botX (OTObject D)),
                             (XBin XEq (XFun FSize (XVar ''_nm'')) (XInt 1),
                              tagS (OTObject D) (XFun FHead (XVar ''_nm'')))]
                        (botX (OTObject D))))
              else
                materialize
                  (navigation_result_type D (nav_target_mult n) (nav_target_unique n))
                  (bind ''_ns'' (tr \<Sigma> M C \<Gamma> e)
                     (XMap [(kItems,
                             XCollectHop ''_o'' idk (pay (XVar ''_ns'')) rt d ''_t''
                               (nav_target_unique n) (tagObj \<Sigma> D ''_t'')),
                            (kBot, XBin XOr (isB (XVar ''_ns'')) (XBool False))])))
      | _ \<Rightarrow> XNull)"
| "tr \<Sigma> M C \<Gamma> (OAllInstances c) =
     materialize (OTSet (OTObject c))
       (XMap [(kItems, XCollectNodes ''_o'' (sigma_class_label \<Sigma> c) True (tagObj \<Sigma> c ''_o'')),
              (kBot, XBool False)])"
| "tr \<Sigma> M C \<Gamma> (OUnary op e) =
     (case infer_type M C \<Gamma> e of
        Some S \<Rightarrow> bind ''_u'' (tr \<Sigma> M C \<Gamma> e) (tr_unary op S (XVar ''_u''))
      | None \<Rightarrow> XNull)"
| "tr \<Sigma> M C \<Gamma> (OBinary op a b) =
     (case (infer_type M C \<Gamma> a, infer_type M C \<Gamma> b) of
        (Some ta, Some tb) \<Rightarrow>
          bindPair (coerce ta (operand_type op ta tb) (tr \<Sigma> M C \<Gamma> a))
                   (coerce tb (operand_type op ta tb) (tr \<Sigma> M C \<Gamma> b))
                   (tr_binop op (operand_type op ta tb)
                      (coerced_type tb (operand_type op ta tb)))
      | _ \<Rightarrow> XNull)"
| "tr \<Sigma> M C \<Gamma> (OSelect src x body) =
     (case infer_type M C \<Gamma> src of
        Some T \<Rightarrow>
          materialize T
            (filterPlan True (vn x) (fromColl (tr \<Sigma> M C \<Gamma> src))
               (tr \<Sigma> M C ((x, elem_type T) # \<Gamma>) body))
      | None \<Rightarrow> XNull)"
| "tr \<Sigma> M C \<Gamma> (OReject src x body) =
     (case infer_type M C \<Gamma> src of
        Some T \<Rightarrow>
          materialize T
            (filterPlan False (vn x) (fromColl (tr \<Sigma> M C \<Gamma> src))
               (tr \<Sigma> M C ((x, elem_type T) # \<Gamma>) body))
      | None \<Rightarrow> XNull)"
| "tr \<Sigma> M C \<Gamma> (OCollect src x body) =
     (case infer_type M C \<Gamma> src of
        Some T \<Rightarrow>
          (case infer_type M C ((x, elem_type T) # \<Gamma>) body of
             Some U \<Rightarrow>
               materialize (OTBag U)
                 (collectPlan (vn x) (fromColl (tr \<Sigma> M C \<Gamma> src))
                    (tr \<Sigma> M C ((x, elem_type T) # \<Gamma>) body))
           | None \<Rightarrow> XNull)
      | None \<Rightarrow> XNull)"
| "tr \<Sigma> M C \<Gamma> (OForAll src x body) =
     (case infer_type M C \<Gamma> src of
        Some T \<Rightarrow>
          quantifier False (vn x) (fromColl (tr \<Sigma> M C \<Gamma> src))
            (tr \<Sigma> M C ((x, elem_type T) # \<Gamma>) body)
      | None \<Rightarrow> XNull)"
| "tr \<Sigma> M C \<Gamma> (OExists src x body) =
     (case infer_type M C \<Gamma> src of
        Some T \<Rightarrow>
          quantifier True (vn x) (fromColl (tr \<Sigma> M C \<Gamma> src))
            (tr \<Sigma> M C ((x, elem_type T) # \<Gamma>) body)
      | None \<Rightarrow> XNull)"

text \<open>The validation query (Realization.realizeViolations):
  MATCH (self:L) WITH self, body WHERE body.__oclBottom = true OR
  body.__oclValue = false RETURN DISTINCT self.<id>.\<close>

definition tagged_query :: "rep_spec \<Rightarrow> ocl_model \<Rightarrow> ocl_invariant \<Rightarrow> cx_query" where
  "tagged_query \<Sigma> M I =
     \<lparr> xq_node = ''self'',
       xq_label = sigma_class_label \<Sigma> (inv_context I),
       xq_with = ''body'',
       xq_body = tr \<Sigma> M (inv_context I) [] (inv_body I),
       xq_where = XBin XOr (XBin XEq (XProp (XVar ''body'') kBot) (XBool True))
                          (XBin XEq (XProp (XVar ''body'') kVal) (XBool False)),
       xq_return = XProp (XVar ''self'') (sigma_id_key \<Sigma>) \<rparr>"

text \<open>Profile of the realization: the supported OCL profile, except equality
  of two collections whose elements are Real.  There the OCL layer compares
  occurrences with HOL equality (Integer 1 and Real 1.0 are different), while
  the tagged encoding carries a Real-typed Integer as a float.\<close>

fun cy_profile :: "ocl_model \<Rightarrow> cname \<Rightarrow> type_env \<Rightarrow> ocl_expr \<Rightarrow> bool" where
  "cy_profile M C \<Gamma> (OLet x e b) =
     (cy_profile M C \<Gamma> e \<and>
      (case infer_type M C \<Gamma> e of Some t \<Rightarrow> cy_profile M C ((x, t) # \<Gamma>) b | None \<Rightarrow> True))"
| "cy_profile M C \<Gamma> (OIf c t f) =
     (cy_profile M C \<Gamma> c \<and> cy_profile M C \<Gamma> t \<and> cy_profile M C \<Gamma> f)"
| "cy_profile M C \<Gamma> (OAttr e a) = cy_profile M C \<Gamma> e"
| "cy_profile M C \<Gamma> (ONav e r) = cy_profile M C \<Gamma> e"
| "cy_profile M C \<Gamma> (OUnary op e) = cy_profile M C \<Gamma> e"
| "cy_profile M C \<Gamma> (OBinary op a b) =
     (cy_profile M C \<Gamma> a \<and> cy_profile M C \<Gamma> b \<and>
      (op \<in> {BEq, BNeq} \<longrightarrow>
         infer_type M C \<Gamma> a \<noteq> Some (OTSet OTReal) \<and>
         infer_type M C \<Gamma> a \<noteq> Some (OTBag OTReal)))"
| "cy_profile M C \<Gamma> (OSelect src x body) =
     (cy_profile M C \<Gamma> src \<and>
      (case infer_type M C \<Gamma> src of Some T \<Rightarrow> cy_profile M C ((x, elem_type T) # \<Gamma>) body
       | None \<Rightarrow> True))"
| "cy_profile M C \<Gamma> (OReject src x body) =
     (cy_profile M C \<Gamma> src \<and>
      (case infer_type M C \<Gamma> src of Some T \<Rightarrow> cy_profile M C ((x, elem_type T) # \<Gamma>) body
       | None \<Rightarrow> True))"
| "cy_profile M C \<Gamma> (OCollect src x body) =
     (cy_profile M C \<Gamma> src \<and>
      (case infer_type M C \<Gamma> src of Some T \<Rightarrow> cy_profile M C ((x, elem_type T) # \<Gamma>) body
       | None \<Rightarrow> True))"
| "cy_profile M C \<Gamma> (OForAll src x body) =
     (cy_profile M C \<Gamma> src \<and>
      (case infer_type M C \<Gamma> src of Some T \<Rightarrow> cy_profile M C ((x, elem_type T) # \<Gamma>) body
       | None \<Rightarrow> True))"
| "cy_profile M C \<Gamma> (OExists src x body) =
     (cy_profile M C \<Gamma> src \<and>
      (case infer_type M C \<Gamma> src of Some T \<Rightarrow> cy_profile M C ((x, elem_type T) # \<Gamma>) body
       | None \<Rightarrow> True))"
| "cy_profile M C \<Gamma> _ = True"

definition tagged_compile :: "rep_spec \<Rightarrow> ocl_model \<Rightarrow> ocl_invariant \<Rightarrow> cx_query option" where
  "tagged_compile \<Sigma> M I =
     (if compile_cypher \<Sigma> M I \<noteq> None \<and> cy_profile M (inv_context I) [] (inv_body I)
      then Some (tagged_query \<Sigma> M I) else None)"

end
