package org.uet.dse.ocl2cypher.core;

import java.util.Objects;

/** Typed Core carrier for one class invariant and its context declaration. */
public record CoreInvariant(String invariantName, String contextClassKey,
                            CoreDeclaration selfVariable, CoreExpr body) {
    public CoreInvariant {
        Objects.requireNonNull(contextClassKey, "context class");
        Objects.requireNonNull(selfVariable, "self variable");
        Objects.requireNonNull(body, "body");
    }
}
