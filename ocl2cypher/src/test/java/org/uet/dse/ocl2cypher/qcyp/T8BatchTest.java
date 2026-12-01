package org.uet.dse.ocl2cypher.qcyp;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertTrue;

import java.math.BigInteger;
import java.util.List;
import org.junit.jupiter.api.Test;
import org.uet.dse.ocl2cypher.core.CoreDeclaration;
import org.uet.dse.ocl2cypher.core.CoreExpr;
import org.uet.dse.ocl2cypher.core.CoreInvariant;
import org.uet.dse.ocl2cypher.diagnostics.SourceSpan;
import org.uet.dse.ocl2cypher.runtime.OclType;

class T8BatchTest {
    private static final SourceSpan S = SourceSpan.UNKNOWN;

    @Test
    void successfulBatchUsesSourceOrder() {
        var units = List.of(
                new QBatchTranslator.BatchUnit("inv-a", invariant("A", bool(true))),
                new QBatchTranslator.BatchUnit("inv-b", invariant("B", bool(true))),
                new QBatchTranslator.BatchUnit("inv-c", invariant("C", bool(false))));
        var result = QBatchTranslator.translate(units);

        assertTrue(result.isSuccess(), () -> "batch: " + result.diagnostics());
        assertEquals(List.of("inv-a", "inv-b", "inv-c"),
                result.value().stream().map(QBatchTranslator.BatchEntry::unitId).toList());

    }

    @Test
    void emptyBatchIsARealSuccess() {
        var result = QBatchTranslator.translate(List.of());
        assertTrue(result.isSuccess());
        assertTrue(result.value().isEmpty());
    }

    @Test
    void missingUnitsAndDuplicateIdsAreRejectedBeforeTranslation() {
        var unit = new QBatchTranslator.BatchUnit("a", invariant("A", bool(true)));
        assertFailure(QBatchTranslator.translate(null), "T_BATCH_UNIT");
        assertFailure(QBatchTranslator.translate(
                java.util.Arrays.asList((QBatchTranslator.BatchUnit) null)), "T_BATCH_UNIT");
        assertFailure(QBatchTranslator.translate(List.of(unit, unit)), "T_DUPLICATE_UNIT_ID");
    }



    @Test
    void firstMiddleAndLastTranslationFailuresCarryTheFailingUnitId() {
        for (int failureIndex = 0; failureIndex < 3; failureIndex++) {
            var units = new java.util.ArrayList<QBatchTranslator.BatchUnit>();
            for (int index = 0; index < 3; index++) {
                String id = "u" + index;
                CoreInvariant invariant = index == failureIndex
                        ? invariant("Bad", integer(1)) : invariant("Good", bool(true));
                units.add(new QBatchTranslator.BatchUnit(id, invariant));
            }
            var result = QBatchTranslator.translate(units);
            assertFailure(result, "T_G_SYNTAX");
            assertFalse(result.isSuccess());
            assertEquals("u" + failureIndex,
                    result.primaryDiagnostic().sourceId().orElseThrow());
        }
    }

    private static void assertFailure(
            org.uet.dse.ocl2cypher.diagnostics.Result<?> result, String code) {
        assertTrue(result.isFailure());
        assertEquals(code, result.primaryDiagnostic().code());
    }

    private static CoreInvariant invariant(String name, CoreExpr body) {
        CoreDeclaration self = new CoreDeclaration(
                name.hashCode(), "self", CoreDeclaration.Kind.SELF, OclType.clazz("C"));
        return new CoreInvariant(name, "C", self, body);
    }



    private static CoreExpr bool(boolean value) {
        return new CoreExpr.LiteralBoolean(S, value);
    }

    private static CoreExpr integer(int value) {
        return new CoreExpr.LiteralInteger(S, BigInteger.valueOf(value));
    }
}
