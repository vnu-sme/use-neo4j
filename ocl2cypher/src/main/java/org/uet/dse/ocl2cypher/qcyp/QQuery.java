package org.uet.dse.ocl2cypher.qcyp;

import java.util.Objects;
import org.uet.dse.ocl2cypher.core.CoreDeclaration;
import org.uet.dse.ocl2cypher.runtime.OclType;

/** A Boolean predicate evaluated for each context object to return violation IDs. */
public record QQuery(QNode.QExpr expressionBody, String contextClassKey,
                     CoreDeclaration selfVariable) {
    public QQuery {
        Objects.requireNonNull(expressionBody, "expression body");
        Objects.requireNonNull(contextClassKey, "context class");
        Objects.requireNonNull(selfVariable, "self variable");
        if (!OclType.BOOLEAN.equals(expressionBody.type)) {
            throw new IllegalArgumentException("invariant query body must be Boolean");
        }
    }
}
