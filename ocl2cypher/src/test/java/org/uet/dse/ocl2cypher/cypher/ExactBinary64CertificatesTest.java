package org.uet.dse.ocl2cypher.cypher;

import java.util.Optional;
import java.util.Set;
import org.uet.dse.ocl2cypher.core.CoreDeclaration;
import org.uet.dse.ocl2cypher.core.CoreExpr;
import org.uet.dse.ocl2cypher.diagnostics.SourceSpan;
import org.uet.dse.ocl2cypher.graph.GraphModel;
import org.uet.dse.ocl2cypher.qcyp.QNode;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.junit.jupiter.api.Assertions.assertEquals;

import java.math.BigDecimal;
import java.math.BigInteger;
import org.junit.jupiter.api.Test;
import org.uet.dse.ocl2cypher.runtime.ExactReal;

class ExactBinary64CertificatesTest {

    @Test
    void decidesExactBinary64RepresentabilityWithoutApproximateRounding() {
        assertTrue(exact("0"));
        assertTrue(exact("0.5"));
        assertFalse(exact("0.1"));
        assertTrue(ExactBinary64Certificates.isExactlyBinary64(
                ExactReal.of(BigInteger.ONE.shiftLeft(53))));
        assertFalse(ExactBinary64Certificates.isExactlyBinary64(
                ExactReal.of(BigInteger.ONE.shiftLeft(53).add(BigInteger.ONE))));
        assertTrue(ExactBinary64Certificates.isExactlyBinary64(
                ExactReal.of(new BigDecimal(Double.MAX_VALUE))));
        assertTrue(ExactBinary64Certificates.isExactlyBinary64(
                ExactReal.of(new BigDecimal(Double.MIN_VALUE))));
        assertFalse(ExactBinary64Certificates.isExactlyBinary64(
                new ExactReal(BigInteger.ONE, BigInteger.ONE.shiftLeft(1075))));
        assertFalse(ExactBinary64Certificates.isExactlyBinary64(
                ExactReal.of(BigInteger.ONE.shiftLeft(1024))));
    }

    private static boolean exact(String decimal) {
        return ExactBinary64Certificates.isExactlyBinary64(
                ExactReal.of(new BigDecimal(decimal)));
    }

    @Test
    void correlationUsesDeclarationIdentityAndKeepsIndependentValuesSeparate() {
        var x = new CoreDeclaration(1, "x",
                CoreDeclaration.Kind.LET,
                org.uet.dse.ocl2cypher.runtime.OclType.REAL);
        var y = new CoreDeclaration(1, "x", x.kind(), x.type());
        var span = SourceSpan.UNKNOWN;
        var first = new QNode.QExpr.Variable(span, x);
        var repeated = new QNode.QExpr.Variable(span, x);
        var independent = new QNode.QExpr.Variable(span, y);
        var domain = new ExactBinary64Certificates.Certificate(Set.of(
                ExactReal.of(BigInteger.ONE), ExactReal.of(BigInteger.ONE.shiftLeft(53))));
        var checker = new ExactBinary64Certificates(new GraphModel("identity"));
        var same = new QNode.QExpr.Binary(span,
                CoreExpr.BinaryOp.NUMERIC_ADD, first, repeated, x.type());
        var different = new QNode.QExpr.Binary(span,
                CoreExpr.BinaryOp.NUMERIC_ADD, first, independent, x.type());
        assertEquals(Set.of(ExactReal.of(BigInteger.TWO), ExactReal.of(BigInteger.ONE.shiftLeft(54))),
                checker.certify(same, declaration -> Optional.of(domain)).orElseThrow().values());
        assertTrue(checker.certify(different, declaration -> Optional.of(domain)).isEmpty());
    }
}
