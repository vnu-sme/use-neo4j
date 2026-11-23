package org.uet.dse.ocl2cypher.graph;

import java.math.BigInteger;
import java.util.List;
import org.junit.jupiter.api.Test;
import static org.junit.jupiter.api.Assertions.*;
import org.uet.dse.ocl2cypher.runtime.OclType;
import org.uet.dse.ocl2cypher.runtime.OclValue;
import org.uet.dse.ocl2cypher.source.model.*;

/** Rejection behavior must survive moving graph postconditions out of runtime. */
public class SnapshotValidationTest {
    public record Case(String name, SchemaModel schema, Snapshot snapshot, String expected) { }

    public static List<Case> cases() {
        var ordinary = schema("input", List.of(), 0, -1, false);
        var unique = schema("input", List.of(), 0, -1, true);
        var bounded = schema("input", List.of(), 1, 1, false);
        var finite = schema("input", List.of(new UmlQualifier("code", OclType.INTEGER,
                List.of(integer(1)))), 0, -1, false);
        var unknownDomain = schema("input", List.of(UmlQualifier.typed("code", OclType.INTEGER)),
                1, -1, false);
        return List.of(
                new Case("valid-empty-slots", ordinary, snapshot().build(), "OK"),
                new Case("valid-defined-and-bottom", ordinary, snapshot()
                        .attribute("p", "age", integer(-3))
                        .attribute("p", "manager", new OclValue.BottomValue(OclType.clazz("Person")))
                        .build(), "OK"),
                new Case("blank-namespace", schema(" ", List.of(), 0, -1, false),
                        snapshot().build(), "G_MODEL_SCOPE"),
                new Case("unknown-dynamic-class", ordinary,
                        Snapshot.builder().object("x", "Missing").build(), "G_SOURCE_WF"),
                new Case("unknown-slot", ordinary, snapshot()
                        .attribute("p", "extra", integer(1)).build(), "VALIDREP_UNKNOWN_SLOT"),
                new Case("ambiguous-inherited-slot", SchemaModel.builder("input")
                        .clazz(UmlClass.of("Parent")).clazz(UmlClass.of("Child", "Parent"))
                        .attribute(UmlAttribute.of("Parent", "age", OclType.INTEGER))
                        .attribute(UmlAttribute.of("Child", "age", OclType.INTEGER)).build(),
                        Snapshot.builder().object("c", "Child").attribute("c", "age", integer(1))
                                .build(), "VALIDREP_GHOST_SLOT"),
                new Case("wrong-slot-type", ordinary, snapshot()
                        .attribute("p", "age", new OclValue.StringValue("wrong")).build(), "G_CODEC_TYPE"),
                new Case("dangling-reference", ordinary, snapshot().attribute("p", "manager",
                        new OclValue.ObjectValue(OclType.clazz("Person"), "absent")).build(),
                        "G_CODEC_REFERENCE"),
                new Case("unknown-association", ordinary, snapshot()
                        .link("Missing", "p", "i").build(), "G_UNMAPPED_ASSOCIATION"),
                new Case("wrong-endpoint-type", ordinary, snapshot()
                        .link("Owns", "p", "other").build(), "VALIDREP_LINK_TYPE"),
                new Case("lower-multiplicity", bounded, snapshot().build(), "VALIDREP_MULTIPLICITY"),
                new Case("upper-multiplicity", bounded, snapshot().object("j", "Item")
                        .link("Owns", "p", "i").link("Owns", "p", "j").build(),
                        "VALIDREP_MULTIPLICITY"),
                new Case("unique-duplicate", unique, snapshot()
                        .link("Owns", "p", "i").link("Owns", "p", "i").build(),
                        "VALIDREP_SET_DUPLICATE"),
                new Case("qualifier-arity", finite, snapshot()
                        .link("Owns", "p", "i").build(), "G_QUALIFIER_ARITY"),
                new Case("qualifier-name", finite, snapshot().link("Owns", "p", "i",
                        List.of(new QualifierValue("wrong", integer(1)))).build(),
                        "VALIDREP_QUALIFIER_NAME"),
                new Case("qualifier-domain", finite, snapshot().link("Owns", "p", "i",
                        List.of(new QualifierValue("code", integer(2)))).build(),
                        "VALIDREP_QUALIFIER_DOMAIN"),
                new Case("qualifier-bottom", finite, snapshot().link("Owns", "p", "i",
                        List.of(new QualifierValue("code", new OclValue.BottomValue(OclType.INTEGER))))
                        .build(), "G_CODEC_QUALIFIER_BOTTOM"),
                new Case("qualifier-domain-required", unknownDomain, snapshot().link("Owns", "p", "i",
                        List.of(new QualifierValue("code", integer(1)))).build(),
                        "VALIDREP_QUALIFIER_DOMAIN_REQUIRED"),
                new Case("valid-qualified", finite, snapshot().link("Owns", "p", "i",
                        List.of(new QualifierValue("code", integer(1)))).build(), "OK"));
    }

    @Test
    void preservesInputAdmissionAndDiagnosticCodes() {
        for (var fixture : cases()) {
            var result = GraphBuilder.build(fixture.schema(), fixture.snapshot());
            assertEquals(fixture.expected(), result.isSuccess() ? "OK"
                    : result.primaryDiagnostic().code(), fixture.name());
        }
    }

    @Test
    void admittedSnapshotsSatisfyIndependentGraphPostconditions() {
        for (var fixture : cases()) {
            if (!fixture.expected().equals("OK")) continue;
            var result = GraphBuilder.build(fixture.schema(), fixture.snapshot());
            assertTrue(result.isSuccess(), fixture.name());
            var checked = ValidRepChecker.check(fixture.schema(), fixture.snapshot(),
                    result.value().graph());
            assertTrue(checked.isSuccess(), () -> fixture.name() + ": " + checked.diagnostics());
            assertEquals(result.value().correspondence(), checked.value().objectCorrespondence());
        }
    }

    private static SchemaModel schema(String namespace, List<UmlQualifier> qualifiers,
                                       int lower, int upper, boolean unique) {
        return SchemaModel.builder(namespace).clazz(UmlClass.of("Person"))
                .clazz(UmlClass.of("Item")).clazz(UmlClass.of("Other"))
                .attribute(UmlAttribute.of("Person", "age", OclType.INTEGER))
                .attribute(UmlAttribute.of("Person", "manager", OclType.clazz("Person")))
                .association(new UmlAssociation("Owns", "Owns", "Person", "owner", 0, -1,
                        "Item", "items", lower, upper, qualifiers, false, unique)).build();
    }

    private static Snapshot.Builder snapshot() {
        return Snapshot.builder().object("p", "Person").object("i", "Item")
                .object("other", "Other");
    }

    private static OclValue.IntegerValue integer(long value) {
        return new OclValue.IntegerValue(BigInteger.valueOf(value));
    }
}
