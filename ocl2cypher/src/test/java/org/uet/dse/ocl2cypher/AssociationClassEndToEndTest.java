package org.uet.dse.ocl2cypher;

import org.uet.dse.ocl2cypher.support.TestPipeline;

import org.uet.dse.ocl2cypher.execution.Neo4jTestSupport;

import org.uet.dse.ocl2cypher.source.model.SnapshotObserver;

import org.uet.dse.ocl2cypher.graph.GraphTestObserver;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;

import java.util.List;
import java.util.Set;
import org.junit.jupiter.api.Test;
import org.uet.dse.ocl2cypher.core.CoreInterpreter;
import org.uet.dse.ocl2cypher.core.CoreLowering;
import org.uet.dse.ocl2cypher.cypher.CypherAst;
import org.uet.dse.ocl2cypher.cypher.Realization;
import org.uet.dse.ocl2cypher.cypher.Serializer;
import org.uet.dse.ocl2cypher.graph.GraphBuilder;
import org.uet.dse.ocl2cypher.graph.GraphModel;
import org.uet.dse.ocl2cypher.qcyp.QCypTranslator;
import org.uet.dse.ocl2cypher.qcyp.QInterpreter;
import org.uet.dse.ocl2cypher.runtime.OclType;
import org.uet.dse.ocl2cypher.runtime.OclValue;
import org.uet.dse.ocl2cypher.source.model.SchemaModel;
import org.uet.dse.ocl2cypher.source.model.Snapshot;
import org.uet.dse.ocl2cypher.source.model.UmlAssociation;
import org.uet.dse.ocl2cypher.source.model.UmlAttribute;
import org.uet.dse.ocl2cypher.source.model.UmlClass;
import org.uet.dse.ocl2cypher.source.omg.OmgAs;

/** Full executable witness for binary association-class navigation. */
class AssociationClassEndToEndTest {

    @Test
    void associationClassMustBeALeafOfTheExecutableProfile() {
        IllegalArgumentException failure = assertThrows(IllegalArgumentException.class,
                () -> SchemaModel.builder("invalid-ac-subtyping")
                        .clazz(UmlClass.of("Doctor"))
                        .clazz(UmlClass.of("Patient"))
                        .clazz(new UmlClass("Prescription", "Prescription", false, true,
                                List.of()))
                        .clazz(new UmlClass("SpecialPrescription", "SpecialPrescription",
                                false, false, List.of("Prescription")))
                        .association(new UmlAssociation("Prescription", "Prescription",
                                "Doctor", "physician", 0, -1,
                                "Patient", "patient", 0, -1,
                                List.of(), false, true))
                        .build());
        assertTrue(failure.getMessage().contains("must be a leaf"));
    }

    @Test
    void reorderingAssociationClassLinksDoesNotRenameParticipantEdges() {
        SchemaModel schema = SchemaModel.builder("parallel-ac")
                .clazz(UmlClass.of("Doctor"))
                .clazz(UmlClass.of("Patient"))
                .clazz(new UmlClass("Prescription", "Prescription", false, true,
                        List.of()))
                .association(new UmlAssociation("Prescription", "Prescription",
                        "Doctor", "physician", 0, -1,
                        "Patient", "patient", 0, -1,
                        List.of(), false, false))
                .build();
        Snapshot forward = Snapshot.builder()
                .object("doctor1", "Doctor").object("patient1", "Patient")
                .object("rx1", "Prescription").object("rx2", "Prescription")
                .associationClassLink("rx1", "Prescription", "doctor1", "patient1")
                .associationClassLink("rx2", "Prescription", "doctor1", "patient1")
                .build();
        Snapshot reversed = Snapshot.builder()
                .object("doctor1", "Doctor").object("patient1", "Patient")
                .object("rx1", "Prescription").object("rx2", "Prescription")
                .associationClassLink("rx2", "Prescription", "doctor1", "patient1")
                .associationClassLink("rx1", "Prescription", "doctor1", "patient1")
                .build();
        var left = GraphBuilder.build(schema, forward);
        var right = GraphBuilder.build(schema, reversed);
        assertTrue(left.isSuccess(), () -> "forward graph: " + left.diagnostics());
        assertTrue(right.isSuccess(), () -> "reversed graph: " + right.diagnostics());
        for (String objectId : List.of("rx1", "rx2")) {
            String objectKey = org.uet.dse.ocl2cypher.graph.GraphKey.object(
                    "parallel-ac", objectId);
            for (String type : List.of(
                    GraphModel.ASSOCIATION_CLASS_SOURCE_PARTICIPANT,
                    GraphModel.ASSOCIATION_CLASS_TARGET_PARTICIPANT)) {
                assertEquals(
                        left.value().graph().outgoing(objectKey, type).get(0).stableKey(),
                        right.value().graph().outgoing(objectKey, type).get(0).stableKey(),
                        objectId + " / " + type);
            }
        }
    }

    @Test
    void fixedParticipantTypesRemainSeparatedByAssociationKey() {
        SchemaModel schema = SchemaModel.builder("two-ac")
                .clazz(UmlClass.of("Doctor"))
                .clazz(UmlClass.of("Patient"))
                .clazz(UmlClass.of("Trial"))
                .clazz(new UmlClass("Prescription", "Prescription", false, true,
                        List.of()))
                .clazz(new UmlClass("Enrollment", "Enrollment", false, true,
                        List.of()))
                .association(new UmlAssociation("Prescription", "Prescription",
                        "Doctor", "physician", 0, -1,
                        "Patient", "patient", 0, -1,
                        List.of(), false, true))
                .association(new UmlAssociation("Enrollment", "Enrollment",
                        "Doctor", "investigator", 0, -1,
                        "Trial", "trial", 0, -1,
                        List.of(), false, true))
                .build();
        Snapshot snapshot = Snapshot.builder()
                .object("doctor", "Doctor")
                .object("patient", "Patient")
                .object("trial", "Trial")
                .object("rx", "Prescription")
                .object("enrollment", "Enrollment")
                .associationClassLink("rx", "Prescription", "doctor", "patient")
                .associationClassLink("enrollment", "Enrollment", "doctor", "trial")
                .build();
        var built = GraphBuilder.build(schema, snapshot);
        assertTrue(built.isSuccess(), () -> built.diagnostics().toString());
        GraphModel graph = built.value().graph();

        assertEquals(List.of("rx"), GraphTestObserver.associationClassObjects(
                graph, schema, "doctor", "Prescription", List.of()));
        assertEquals(List.of("enrollment"), GraphTestObserver.associationClassObjects(
                graph, schema, "doctor", "Enrollment", List.of()));
        assertEquals(List.of("patient"), GraphTestObserver.linkTargets(
                graph, schema, "doctor", "patient", false, List.of()));
        assertEquals(List.of("trial"), GraphTestObserver.linkTargets(
                graph, schema, "doctor", "trial", false, List.of()));
    }

    private static SchemaModel schema() {
        return schema("medical");
    }

    private static SchemaModel schema(String modelKey) {
        return SchemaModel.builder(modelKey)
                .clazz(UmlClass.of("Doctor"))
                .clazz(UmlClass.of("Patient"))
                .clazz(new UmlClass("Prescription", "Prescription", false, true, List.of()))
                .attribute(UmlAttribute.of("Prescription", "dosage", OclType.STRING))
                .association(new UmlAssociation("Prescription", "Prescription",
                        "Doctor", "physician", 0, -1,
                        "Patient", "patient", 0, -1,
                        List.of(), false, true))
                .build();
    }

    private static final String INVARIANT = "context Doctor inv DailyPrescriptions: "
            + "self.Prescription->forAll(rx | rx.dosage = 'daily') "
            + "and self.Prescription->size() = 2 "
            + "and self.patient->size() = 2";

    private static Snapshot snapshot() {
        return Snapshot.builder()
                .object("doctor1", "Doctor")
                .object("doctor2", "Doctor")
                .object("patient1", "Patient")
                .object("patient2", "Patient")
                .object("rx1", "Prescription")
                .attribute("rx1", "dosage", new OclValue.StringValue("daily"))
                .object("rx2", "Prescription")
                .attribute("rx2", "dosage", new OclValue.StringValue("daily"))
                .associationClassLink("rx1", "Prescription", "doctor1", "patient1")
                .associationClassLink("rx2", "Prescription", "doctor1", "patient2")
                .build();
    }

    @Test
    void participantToLinkObjectPreservesIdentityAttributesAndCypherPattern() {
        SchemaModel schema = schema();
        Snapshot snapshot = snapshot();
        String ocl = INVARIANT;

        var frontend = org.uet.dse.ocl2cypher.api.FrontendCompiler.compile(ocl, schema);
        assertTrue(frontend.isSuccess(), () -> "frontend: " + frontend.diagnostics());
        OmgAs.OmgDocument document = frontend.value().get(0);
        assertTrue(containsAssociationClassCall(
                document.constraints.get(0).specification.bodyExpression));

        var lowered = CoreLowering.lower(schema, document, document.constraints.get(0));
        assertTrue(lowered.isSuccess(), () -> "lowering: " + lowered.diagnostics());
        var built = GraphBuilder.build(schema, snapshot);
        assertTrue(built.isSuccess(), () -> "graph: " + built.diagnostics());
        GraphModel graph = built.value().graph();

        assertEquals(List.of("rx1", "rx2"), SnapshotObserver.associationClassObjects(snapshot, 
                schema, "Prescription", "doctor1", List.of()));
        assertEquals(List.of("rx1", "rx2"), GraphTestObserver.associationClassObjects(
                graph, schema, "doctor1", "Prescription", List.of()));
        String rx1Key = org.uet.dse.ocl2cypher.graph.GraphKey.object("medical", "rx1");
        assertEquals("ASSOCIATION_CLASS_OBJECT", graph.node(rx1Key).observationRole());
        assertTrue(graph.node(rx1Key).labels()
                .containsAll(List.of("Object", "AssociationClassObject", "Prescription")));
        String prescriptionClassKey = org.uet.dse.ocl2cypher.graph.GraphKey.clazz(
                "medical", "Prescription");
        assertEquals(1, graph.incoming(prescriptionClassKey,
                GraphModel.ASSOCIATION_CLASS_SCHEMA_SOURCE).size());
        assertEquals(1, graph.outgoing(prescriptionClassKey,
                GraphModel.ASSOCIATION_CLASS_SCHEMA_TARGET).size());
        assertTrue(graph.nodes().stream().noneMatch(node ->
                "ASSOCIATION_DECLARATION".equals(node.observationRole())));
        assertEquals(1, graph.outgoing(rx1Key,
                GraphModel.ASSOCIATION_CLASS_SOURCE_PARTICIPANT).size());
        assertEquals(1, graph.outgoing(rx1Key,
                GraphModel.ASSOCIATION_CLASS_TARGET_PARTICIPANT).size());

        var translated = QCypTranslator.translate(lowered.value());
        assertTrue(translated.isSuccess(), () -> "translation: " + translated.diagnostics());
        List<String> qViolations = QInterpreter.violations(
                schema, graph, lowered.value(), translated.value());
        assertEquals(Set.of("doctor2"), Set.copyOf(qViolations));

        CoreInterpreter.Env coreEnvironment = new CoreInterpreter.Env();
        coreEnvironment.bind(lowered.value().selfVariable(),
                new OclValue.ObjectValue(OclType.clazz("Doctor"), "doctor2"));
        OclValue coreValue = CoreInterpreter.evalUnit(
                schema, snapshot, lowered.value(), coreEnvironment);
        assertEquals(OclValue.BooleanValue.Bool3.FALSE,
                ((OclValue.BooleanValue) coreValue).bool());

        var realized = Realization.realize(translated.value(), graph,
                CypherAst.Dialect.CYPHER_5);
        assertTrue(realized.isSuccess(), () -> "realization: " + realized.diagnostics());
        String cypher = Serializer.cypherText(realized.value());
        org.uet.dse.ocl2cypher.cypher.Neo4jCypherParserGate.assertParses(cypher);
        assertTrue(cypher.contains("AssociationClassObject"), cypher);
        assertTrue(cypher.contains(GraphModel.ASSOCIATION_CLASS_SOURCE_PARTICIPANT), cypher);
        assertTrue(cypher.contains(GraphModel.ASSOCIATION_CLASS_TARGET_PARTICIPANT), cypher);
    }

    @Test
    void associationClassViolationSetMatchesRealNeo4jWhenEnabled() {
        Neo4jTestSupport.assumeEnabled("OCL2CYPHER_RUN_NEO4J_E2E");
        String modelKey = "ocl2cypher-e2e-association-class-" + java.util.UUID.randomUUID();
        SchemaModel schema = schema(modelKey);
        Snapshot snapshot = snapshot();
        var pipeline = TestPipeline.compile(INVARIANT, schema, snapshot);
        var execution = Neo4jTestSupport.runOnce(Serializer.serialize(pipeline.artifact()),
                pipeline.graph());
        assertTrue(execution.isSuccess(), () -> "Neo4j: " + execution.diagnostics());
        assertEquals(Set.of("doctor2"), Set.copyOf(execution.value().violationIds()));
    }

    private static boolean containsAssociationClassCall(OmgAs.OclExpression expression) {
        if (expression instanceof OmgAs.AssociationClassCallExp) return true;
        if (expression instanceof OmgAs.OperationCallExp operation) {
            if (containsAssociationClassCall(operation.source)) return true;
            return operation.argument.stream().anyMatch(
                    AssociationClassEndToEndTest::containsAssociationClassCall);
        }
        if (expression instanceof OmgAs.IteratorExp iterator) {
            return containsAssociationClassCall(iterator.source)
                    || containsAssociationClassCall(iterator.body);
        }
        return false;
    }
}
