theory UnitTests
  imports Printer
begin

section \<open>Expression tests with expected outcomes proved from the semantics\<close>

text \<open>
  Each test is \<open>(name, uses neo4j_dom, e, v)\<close>; the lemma below proves that the
  formal semantics of \<open>e\<close> is exactly \<open>{v}\<close>.  The test runner executes
  \<open>RETURN e AS r\<close> on Neo4j and compares.  \<open>v = None\<close> means that the
  semantics makes no claim (for instance a run-time error); Neo4j's
  behaviour is then only reported.  Float results are written in the
  unnormalised form the semantics computes; the printer normalises them.
\<close>

abbreviation Ei :: "int \<Rightarrow> cexpr" where "Ei i \<equiv> ELit (LInt i)"
abbreviation Ef :: "real \<Rightarrow> cexpr" where "Ef r \<equiv> ELit (LFloat r)"
abbreviation Es :: "string \<Rightarrow> cexpr" where "Es s \<equiv> ELit (LStr s)"

definition unit_tests :: "(string \<times> bool \<times> cexpr \<times> cval option) list" where
  "unit_tests = [
    (''eq_null_null'', False, EBin XEq ENullE ENullE, Some CNull),
    (''neq_null_int'', False, EBin XNeq ENullE (Ei 1), Some CNull),
    (''eq_int_float'', False, EBin XEq (Ei 1) (Ef 1), Some (CBool True)),
    (''eq_int_str'', False, EBin XEq (Ei 1) (Es ''1''), Some (CBool False)),
    (''eq_bool_int'', False, EBin XEq ETrue (Ei 1), Some (CBool False)),
    (''eq_str'', False, EBin XEq (Es ''abc'') (Es ''abc''), Some (CBool True)),
    (''lt_null'', False, EBin XLt (Ei 1) ENullE, Some CNull),
    (''lt_int_str'', False, EBin XLt (Ei 1) (Es ''a''), Some CNull),
    (''lt_bool_int'', False, EBin XLt ETrue (Ei 1), Some CNull),
    (''lt_str'', False, EBin XLt (Es ''a'') (Es ''b''), Some (CBool True)),
    (''lt_str_case'', False, EBin XLt (Es ''B'') (Es ''a''), Some (CBool True)),
    (''lt_str_prefix'', False, EBin XLt (Es ''ab'') (Es ''a''), Some (CBool False)),
    (''lt_str_empty'', False, EBin XLt (Es '''') (Es ''a''), Some (CBool True)),
    (''ge_str_eq'', False, EBin XGe (Es ''a'') (Es ''a''), Some (CBool True)),
    (''lt_bool'', False, EBin XLt EFalse ETrue, Some (CBool True)),
    (''ge_float_int'', False, EBin XGe (Ef (3/2)) (Ei 1), Some (CBool True)),
    (''list_eq_null'', False, EBin XEq (EList [Ei 1, ENullE]) (EList [Ei 1, ENullE]), Some CNull),
    (''list_eq_false'', False, EBin XEq (EList [Ei 2, ENullE]) (EList [Ei 1, ENullE]), Some (CBool False)),
    (''list_eq_length'', False, EBin XEq (EList [Ei 1]) (EList [Ei 1, Ei 2]), Some (CBool False)),
    (''list_neq_length'', False, EBin XNeq (EList [Ei 1]) (EList [Ei 1, ENullE]), Some (CBool True)),
    (''list_eq_numeric'', False, EBin XEq (EList [Ei 1, Ei 2]) (EList [Ef 1, Ef 2]), Some (CBool True)),
    (''list_eq_nested'', False, EBin XEq (EList [EList [Ei 1, ENullE]]) (EList [EList [Ei 1, ENullE]]), Some CNull),
    (''and_null_false'', False, EBin XAnd ENullE EFalse, Some (CBool False)),
    (''and_null_true'', False, EBin XAnd ENullE ETrue, Some CNull),
    (''or_null_true'', False, EBin XOr ENullE ETrue, Some (CBool True)),
    (''or_null_false'', False, EBin XOr ENullE EFalse, Some CNull),
    (''not_null'', False, ENot ENullE, Some CNull),
    (''xor_null'', False, EBin XXor ETrue ENullE, Some CNull),
    (''xor'', False, EBin XXor ETrue EFalse, Some (CBool True)),
    (''and_int'', False, EBin XAnd (Ei 1) ETrue, None),
    (''not_int'', False, ENot (Ei 1), None),
    (''in_null'', False, EBin XIn ENullE (EList [Ei 1]), Some CNull),
    (''in_null_empty'', False, EBin XIn ENullE (EList []), Some (CBool False)),
    (''in_unknown'', False, EBin XIn (Ei 2) (EList [Ei 1, ENullE]), Some CNull),
    (''in_found'', False, EBin XIn (Ei 1) (EList [Ei 1, ENullE]), Some (CBool True)),
    (''in_list_elem'', False, EBin XIn (EList [Ei 1]) (EList [EList [Ei 1], EList [Ei 2]]), Some (CBool True)),
    (''in_list_null'', False, EBin XIn (EList [Ei 1, ENullE]) (EList [EList [Ei 1, ENullE]]), Some CNull),
    (''in_null_list'', False, EBin XIn (Ei 1) ENullE, Some CNull),
    (''case_null_cond'', False, ECase [(ENullE, Ei 1)] (Some (Ei 2)), Some (CInt 2)),
    (''case_no_else'', False, ECase [(EFalse, Ei 1)] None, Some CNull),
    (''case_lazy'', False, ECase [(ETrue, Ei 1)] (Some (EBin XDiv (Ei 1) (Ei 0))), Some (CInt 1)),
    (''case_int_cond'', False, ECase [(Ei 1, Ei 2)] None, None),
    (''div_trunc'', False, EBin XDiv (Ei (-7)) (Ei 2), Some (CInt (-3))),
    (''div_exact'', False, EBin XDiv (Ei 6) (Ei 3), Some (CInt 2)),
    (''div_neg'', False, EBin XDiv (Ei (-6)) (Ei 4), Some (CInt (-1))),
    (''mod_trunc'', False, EBin XMod (Ei (-7)) (Ei 2), Some (CInt (-1))),
    (''mod_neg_divisor'', False, EBin XMod (Ei 7) (Ei (-2)), Some (CInt 1)),
    (''mod_neg_divisor2'', False, EBin XMod (Ei 6) (Ei (-4)), Some (CInt 2)),
    (''div_zero'', False, EBin XDiv (Ei 1) (Ei 0), None),
    (''mod_zero'', False, EBin XMod (Ei 5) (Ei 0), None),
    (''float_div_zero'', False, EBin XDiv (Ef 1) (Ei 0), None),
    (''div_null'', False, EBin XDiv ENullE (Ei 0), Some CNull),
    (''float_div'', False, EBin XDiv (Ef 7) (Ei 2), Some (CFloat (7 / 2))),
    (''float_rem'', False, EBin XMod (Ef (-15/2)) (Ei 2), Some (CFloat (real_rem (-15/2) 2))),
    (''add_mixed'', False, EBin XAdd (Ei 1) (Ef (3/2)), Some (CFloat (1 + 3/2))),
    (''mul_mixed'', False, EBin XMul (Ei 2) (Ef (3/2)), Some (CFloat (2 * (3/2)))),
    (''sub_mixed'', False, EBin XSub (Ef (1/2)) (Ei 1), Some (CFloat (1/2 - 1))),
    (''add_null'', False, EBin XAdd (Ei 1) ENullE, Some CNull),
    (''str_concat'', False, EBin XAdd (Es ''a'') (Es ''b''), Some (CStr ''ab'')),
    (''list_concat'', False, EBin XAdd (EList [Ei 1]) (EList [Ei 2]), Some (CList [CInt 1, CInt 2])),
    (''neg'', False, ENeg (Ei 3), Some (CInt (-3))),
    (''neg_null'', False, ENeg ENullE, Some CNull),
    (''neg_str'', False, ENeg (Es ''a''), None),
    (''int64_max'', True, EBin XAdd (Ei (2^63 - 2)) (Ei 1), Some (CInt (2^63 - 1))),
    (''int64_overflow'', True, EBin XAdd (Ei (2^63 - 1)) (Ei 1), None),
    (''size_null'', False, EFun FSize [ENullE], Some CNull),
    (''size_list'', False, EFun FSize [EList [Ei 1, ENullE]], Some (CInt 2)),
    (''size_str'', False, EFun FSize [Es ''abc''], Some (CInt 3)),
    (''size_str_quote'', False, EFun FSize [Es (''it'' @ [CHR 0x27] @ ''s'')], Some (CInt 4)),
    (''size_int'', False, EFun FSize [Ei 5], None),
    (''head_empty'', False, EFun FHead [EList []], Some CNull),
    (''head_null'', False, EFun FHead [ENullE], Some CNull),
    (''head_null_first'', False, EFun FHead [EList [ENullE, Ei 1]], Some CNull),
    (''coalesce_false'', False, EFun FCoalesce [ENullE, EFalse], Some (CBool False)),
    (''coalesce_nulls'', False, EFun FCoalesce [ENullE, ENullE], Some CNull),
    (''to_float'', False, EFun FToFloat [Ei 1], Some (CFloat 1)),
    (''to_float_null'', False, EFun FToFloat [ENullE], Some CNull),
    (''is_null'', False, EIsNull ENullE, Some (CBool True)),
    (''is_not_null'', False, EIsNotNull (Ei 1), Some (CBool True)),
    (''prop_of_null'', False, EProp ENullE ''k'', Some CNull),
    (''comp_where'', False, EListComp ''x'' (EList [ETrue, ENullE, EFalse]) (Some (EVar ''x'')) (Some (Ei 1)),
       Some (CList [CInt 1])),
    (''comp_map'', False, EListComp ''x'' (EList [Ei 1, Ei 2, Ei 3]) (Some (EBin XGt (EVar ''x'') (Ei 1)))
       (Some (EBin XMul (EVar ''x'') (Ei 10))), Some (CList [CInt 20, CInt 30])),
    (''comp_mixed'', False, EListComp ''x'' (EList [Ei 1, Es ''a'']) (Some (EBin XGt (EVar ''x'') (Ei 0))) None,
       Some (CList [CInt 1])),
    (''comp_null'', False, EListComp ''x'' ENullE None None, Some CNull),
    (''comp_not_null'', False,
       EFun FSize [EListComp ''x'' (EList [Ei 1, ENullE, Ei 2]) (Some (EIsNotNull (EVar ''x''))) None],
       Some (CInt 2)),
    (''comp_shadow'', False,
       EListComp ''x'' (EList [Ei 1, Ei 2]) None
         (Some (EFun FHead [EListComp ''x'' (EList [EBin XMul (EVar ''x'') (Ei 10)]) None None])),
       Some (CList [CInt 10, CInt 20])),
    (''bind_idiom'', False, EFun FHead [EListComp ''x'' (EList [Ei 5]) None (Some (EBin XAdd (EVar ''x'') (Ei 1)))],
       Some (CInt 6)),
    (''any_null'', False, EQuant QAny ''x'' (EList [ENullE, EFalse]) (EVar ''x''), Some CNull),
    (''all_false'', False, EQuant QAll ''x'' (EList [ENullE, EFalse]) (EVar ''x''), Some (CBool False)),
    (''all_empty'', False, EQuant QAll ''x'' (EList []) (EVar ''x''), Some (CBool True)),
    (''none_null'', False, EQuant QNone ''x'' (EList [ENullE]) (EVar ''x''), Some CNull),
    (''any_null_list'', False, EQuant QAny ''x'' ENullE (EVar ''x''), Some CNull),
    (''any_int'', False, EQuant QAny ''x'' (EList [Ei 1]) (EVar ''x''), None),
    (''reduce_sum'', False, EReduce ''a'' (Ei 0) ''x'' (EList [Ei 1, Ei 2, Ei 3]) (EBin XAdd (EVar ''a'') (EVar ''x'')),
       Some (CInt 6)),
    (''reduce_null'', False, EReduce ''a'' (Ei 0) ''x'' ENullE (EBin XAdd (EVar ''a'') (EVar ''x'')), Some CNull),
    (''reduce_float'', False, EReduce ''a'' (Ei 0) ''x'' (EList [Ef (3/2), Ei 2]) (EBin XAdd (EVar ''a'') (EVar ''x'')),
       Some (CFloat (0 + 3/2 + 2))),
    (''reduce_null_elem'', False, EReduce ''a'' (Ei 0) ''x'' (EList [Ei 1, ENullE]) (EBin XAdd (EVar ''a'') (EVar ''x'')),
       Some CNull)
  ]"

lemma unit_tests_hold:
  "list_all (\<lambda>(n, nd, e, v). ceval_in (if nd then neo4j_dom else exact_dom) G Map.empty e = {v}) unit_tests"
  unfolding unit_tests_def
  by (simp add: c_order_def bool_op_def c_in_def c_div_def c_mod_def c_arith_def div_trunc_def mod_trunc_def
                c_quant_def neo4j_dom_def int64_def dchk_def bin_in_def)

definition unit_json :: string where
  "unit_json = jarr (map (\<lambda>(n, nd, e, v).
      jobj [(''name'', jstr n), (''neo4j_dom'', if nd then ''true'' else ''false''),
            (''query'', jstr (''RETURN '' @ cx e @ '' AS '' @ qid ''r'')), (''expect'', outcome_json v)]) unit_tests)"

end
