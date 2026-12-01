package org.uet.dse.ocl2cypher.runtime;

import java.math.BigDecimal;
import java.math.BigInteger;
import java.util.List;
import org.junit.jupiter.api.Test;

import static org.junit.jupiter.api.Assertions.*;

/**
 * Executable refinement checks for F-3a--d on well-typed runtime values: total
 * OCL equality is {@link OclValue#equals}, and hashCode agrees with it so that
 * Set/Bag values can rely on hashing.
 */
class OclEqualityContractTest {

    @Test
    void equalityIsTotalAndAnEquivalenceOnEveryAtomicCarrier() {
        List<List<OclValue>> carriers = List.of(
                List.of(bottom(OclType.BOOLEAN), bool(true), bool(false)),
                List.of(bottom(OclType.INTEGER), integer(0), integer(1)),
                List.of(bottom(OclType.REAL), real("0.5"), real("1.0")),
                List.of(bottom(OclType.STRING), string("a"), string("b")),
                List.of(bottom(OclType.clazz("Person")), object("p1"), object("p2"))
        );
        for (List<OclValue> carrier : carriers) {
            assertEquivalence(carrier);
        }
    }

    @Test
    void exactRealEqualityUsesNormalizedNumericValue() {
        OclValue halfDecimal = real("0.5");
        OclValue halfRational = new OclValue.RealValue(
                new ExactReal(BigInteger.valueOf(2), BigInteger.valueOf(4)));
        assertEquals(halfDecimal, halfRational);
        assertEquals(halfDecimal, halfRational);
    }

    @Test
    void setEqualityIsExtensionalAndSeparatesThreeBottomStates() {
        OclType type = OclType.set(OclType.INTEGER);
        OclValue zero = integer(0);
        OclValue one = integer(1);
        OclValue elementBottom = bottom(OclType.INTEGER);
        OclValue empty = new OclValue.SetValue(type, List.of());
        OclValue reordered = new OclValue.SetValue(type, List.of(one, zero));
        OclValue canonical = new OclValue.SetValue(type, List.of(zero, one, zero));
        OclValue withElementBottom = new OclValue.SetValue(type, List.of(elementBottom));
        OclValue wholeBottom = bottom(type);

        assertEquals(reordered, canonical);
        assertEquals(2, ((OclValue.SetValue) canonical).size());
        assertNotEquals(empty, withElementBottom);
        assertNotEquals(empty, wholeBottom);
        assertNotEquals(withElementBottom, wholeBottom);
        assertEquivalence(List.of(empty, reordered, canonical, withElementBottom, wholeBottom));
    }

    @Test
    void bagEqualityUsesMultiplicityButNotOccurrenceOrder() {
        OclType type = OclType.bag(OclType.INTEGER);
        OclValue zero = integer(0);
        OclValue one = integer(1);
        OclValue elementBottom = bottom(OclType.INTEGER);
        OclValue a = new OclValue.BagValue(type, List.of(zero, one, zero));
        OclValue permutation = new OclValue.BagValue(type, List.of(zero, zero, one));
        OclValue fewer = new OclValue.BagValue(type, List.of(zero, one));
        OclValue twoBottoms = new OclValue.BagValue(type,
                List.of(elementBottom, bottom(OclType.INTEGER)));
        OclValue oneBottom = new OclValue.BagValue(type, List.of(elementBottom));
        OclValue wholeBottom = bottom(type);

        assertEquals(a, permutation);
        assertNotEquals(a, fewer);
        assertNotEquals(twoBottoms, oneBottom);
        assertNotEquals(oneBottom, wholeBottom);
        assertEquivalence(List.of(a, permutation, fewer, twoBottoms, oneBottom, wholeBottom));
    }

    private static void assertEquivalence(List<OclValue> values) {
        for (OclValue a : values) {
            assertTrue(a.equals(a), "reflexivity: " + a);
            for (OclValue b : values) {
                boolean ab = a.equals(b);
                assertEquals(ab, b.equals(a), "symmetry: " + a + ", " + b);
                if (ab) assertEquals(a.hashCode(), b.hashCode(), "hashCode: " + a + ", " + b);
                for (OclValue c : values) {
                    if (ab && b.equals(c)) {
                        assertTrue(a.equals(c), "transitivity: " + a + ", " + b + ", " + c);
                    }
                }
            }
        }
    }

    private static OclValue bottom(OclType type) {
        return new OclValue.BottomValue(type);
    }

    private static OclValue bool(boolean value) {
        return new OclValue.BooleanValue(OclType.BOOLEAN,
                value ? OclValue.BooleanValue.Bool3.TRUE : OclValue.BooleanValue.Bool3.FALSE);
    }

    private static OclValue integer(long value) {
        return new OclValue.IntegerValue(BigInteger.valueOf(value));
    }

    private static OclValue real(String value) {
        return new OclValue.RealValue(new BigDecimal(value));
    }

    private static OclValue string(String value) {
        return new OclValue.StringValue(value);
    }

    private static OclValue object(String id) {
        return new OclValue.ObjectValue(OclType.clazz("Person"), id);
    }
}
