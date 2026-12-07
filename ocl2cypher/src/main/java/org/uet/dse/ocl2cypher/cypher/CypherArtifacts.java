package org.uet.dse.ocl2cypher.cypher;

import java.util.*;
import org.uet.dse.ocl2cypher.cypher.CypherAst.*;
import org.uet.dse.ocl2cypher.runtime.OclType;

/**
 * Tagged-value vocabulary shared by the realization rules: the payload, bottom,
 * scalar, object and collection carriers, and the expressions that build or
 * observe them. Tagged values stay distinct from native {@code null}.
 */
public final class CypherArtifacts {

    private CypherArtifacts() {
    }

    public static final String OCL_BOTTOM = "__oclBottom";
    public static final String OCL_KIND = "__oclKind";
    public static final String OCL_TYPE = "__oclType";
    public static final String OCL_ITEMS = "__oclItems";
    public static final String OCL_VALUE = "__oclValue";

    /** Type tag used in the tagged collection; stable within this profile. */
    public static String typeTag(OclType t) {
        Objects.requireNonNull(t, "type");
        return switch (t.kind()) {
            case BOOLEAN -> "Boolean3";
            case INTEGER -> "Integer";
            case REAL -> "Real";
            case STRING -> "String";
            case CLASS -> "Class:" + t.className();
            case SET -> "Set<" + typeTag(t.elementType()) + ">";
            case BAG -> "Bag<" + typeTag(t.elementType()) + ">";
        };
    }

    /**
     * Canonical type tag carried by a physical value. A defined collection
     * carries its element type because {@code __oclKind} already identifies
     * Set versus Bag; a whole-collection bottom carries the complete
     * collection type so it cannot be confused with an element bottom.
     */
    public static String carrierTypeTag(OclType type, boolean wholeBottom) {
        return type.isCollection() && !wholeBottom
                ? typeTag(type.elementType())
                : typeTag(type);
    }

    public static CypherExpr bottomLiteral(OclType t) {
        if (t.isCollection()) {
            return collectionTag(t, new ListExpr(List.of()), new BooleanLiteral(true));
        }
        return new MapExpr(List.of(
                new MapEntry(OCL_BOTTOM, new BooleanLiteral(true)),
                new MapEntry(OCL_TYPE, new StringLiteral(typeTag(t))),
                new MapEntry(OCL_VALUE, new NullLiteral())));
    }

    public static CypherExpr taggedScalar(OclType t, CypherExpr payload) {
        return new MapExpr(List.of(
                new MapEntry(OCL_BOTTOM, new BooleanLiteral(false)),
                new MapEntry(OCL_TYPE, new StringLiteral(typeTag(t))),
                new MapEntry(OCL_VALUE, payload)));
    }

    public static CypherExpr collectionTag(OclType collType, CypherExpr itemsList) {
        return collectionTag(collType, itemsList, new BooleanLiteral(false));
    }

    /**
     * Tagged collection with an explicit whole-collection bottom flag.  This
     * overload is used at a plan/value boundary, where an empty occurrence
     * list and a bottom source must remain observably different.
     */
    public static CypherExpr collectionTag(OclType collType, CypherExpr itemsList,
                                           CypherExpr wholeBottom) {
        String kind = collType.kind() == OclType.Kind.SET ? "SET" : "BAG";
        CypherExpr typeTag = new CaseExpr(List.of(
                new WhenThen(wholeBottom,
                        new StringLiteral(carrierTypeTag(collType, true)))),
                new StringLiteral(carrierTypeTag(collType, false)));
        return new MapExpr(List.of(
                new MapEntry(OCL_BOTTOM, wholeBottom),
                new MapEntry(OCL_KIND, new StringLiteral(kind)),
                new MapEntry(OCL_TYPE, typeTag),
                new MapEntry(OCL_ITEMS, itemsList)));
    }
    static CypherExpr taggedObject(String alias, OclType type) {
        return taggedScalar(type, new PropertyAccess(new VariableExpr(alias), "use_id"));
    }

    /** {@code CASE WHEN bottomCondition THEN ⊥_type ELSE tagged(type, payload) END}. */
    static CypherExpr guarded(CypherExpr bottomCondition, OclType type, CypherExpr payload) {
        return new CaseExpr(List.of(new WhenThen(bottomCondition, bottomLiteral(type))),
                taggedScalar(type, payload));
    }

    /**
     * USE operations that are total on an undefined source (includes, excludes,
     * count): the result is the defined value {@code onBottom} instead of bottom.
     */
    static CypherExpr defaultedWhenBottom(CypherExpr bottomCondition, OclType type,
                                          CypherExpr onBottom, CypherExpr payload) {
        return new CaseExpr(List.of(new WhenThen(bottomCondition, taggedScalar(type, onBottom))),
                taggedScalar(type, payload));
    }

    /** True when either tagged operand is bottom. */
    static CypherExpr anyBottom(CypherExpr left, CypherExpr right) {
        return new BinaryExpr(BinaryOp.OR, isBottom(left), isBottom(right));
    }

    static CypherExpr isBottom(CypherExpr e) {
        return new BinaryExpr(BinaryOp.EQUAL,
                new PropertyAccess(e, CypherArtifacts.OCL_BOTTOM), new BooleanLiteral(true));
    }

    static CypherExpr isDefinedBoolean(CypherExpr value, boolean expected) {
        return new BinaryExpr(BinaryOp.AND, new UnaryExpr(UnaryOp.NOT, isBottom(value)),
                new BinaryExpr(BinaryOp.EQUAL, payload(value), new BooleanLiteral(expected)));
    }

    static CypherExpr or(CypherExpr left, CypherExpr right) {
        return new BinaryExpr(BinaryOp.OR, left, right);
    }

    static CypherExpr payload(CypherExpr e) {
        return new PropertyAccess(e, CypherArtifacts.OCL_VALUE);
    }
}
