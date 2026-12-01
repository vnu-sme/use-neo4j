package org.uet.dse.ocl2cypher.cypher;

import org.junit.jupiter.api.Test;
import org.uet.dse.ocl2cypher.runtime.OclType;
import org.uet.dse.ocl2cypher.runtime.OclValue;
import org.uet.dse.ocl2cypher.source.model.SchemaModel;
import org.uet.dse.ocl2cypher.source.model.Snapshot;
import org.uet.dse.ocl2cypher.source.model.UmlAssociation;
import org.uet.dse.ocl2cypher.source.model.UmlAttribute;
import org.uet.dse.ocl2cypher.source.model.UmlClass;
import org.uet.dse.ocl2cypher.support.TestPipeline;

import static org.junit.jupiter.api.Assertions.*;

/** Invariant predicates involving scalar and collection subexpressions yield IDS. */
class InvariantSerializationMatrixTest {

    private static SchemaModel schema() {
        return SchemaModel.builder("matrix")
                .clazz(UmlClass.of("Person"))
                .clazz(UmlClass.of("Company"))
                .clazz(UmlClass.of("Employee"))
                .attribute(UmlAttribute.of("Person", "name", OclType.STRING))
                .attribute(UmlAttribute.of("Person", "active", OclType.BOOLEAN))
                .attribute(UmlAttribute.of("Employee", "role", OclType.STRING))
                .attribute(UmlAttribute.of("Employee", "remote", OclType.BOOLEAN))
                .association(UmlAssociation.binary("employment", "Company", "employer",
                        "Employee", "employees"))
                .build();
    }

    private static Snapshot snapshot() {
        return Snapshot.builder()
                .object("acme", "Company")
                .object("alice", "Person")
                .attribute("alice", "name", new OclValue.StringValue("Alice"))
                .attribute("alice", "active",
                        new OclValue.BooleanValue(OclType.BOOLEAN, OclValue.BooleanValue.Bool3.TRUE))
                .object("bob", "Employee")
                .attribute("bob", "role", new OclValue.StringValue("Engineer"))
                .attribute("bob", "remote",
                        new OclValue.BooleanValue(OclType.BOOLEAN, OclValue.BooleanValue.Bool3.FALSE))
                .link("employment", "acme", "bob")
                .build();
    }

    private static void assertViolationRow(String ocl, String description,
                                           SchemaModel sm, Snapshot sn) {
        var artifact = TestPipeline.compile(ocl, sm, sn).artifact();
        CypherAstWellFormednessValidator.validate(artifact);
        assertEquals(CypherAst.ResultShape.IDS, artifact.contract().shape(), description);
        String cypher = Serializer.cypherText(artifact);
        Neo4jCypherParserGate.assertParses(cypher);
    }




    @Test
    void violationsIds_simpleInvariant() {
        assertViolationRow(
                "context Person inv IsNamed: self.name <> ''",
                "VIOLATIONS×IDS simple", schema(), snapshot());
    }

    @Test
    void violationsIds_letExpression() {
        assertViolationRow(
                "context Person inv LetName: let n = self.name in n <> ''",
                "VIOLATIONS×IDS let", schema(), snapshot());
    }

    @Test
    void violationsIds_ifElse() {
        assertViolationRow(
                "context Person inv IfActive: if self.active then true else false endif",
                "VIOLATIONS×IDS if/else", schema(), snapshot());
    }

    @Test
    void invariantScalar_contextualExpression() {
        assertViolationRow("context Person inv Probe: self.name <> ''",
                "valueScalar_contextualExpression", schema(), snapshot());
    }

    @Test
    void invariantScalar_ifElse() {
        assertViolationRow("context Person inv Probe: (if self.active then 'active' else 'inactive' endif) <> ''",
                "valueScalar_ifElse", schema(), snapshot());
    }

    @Test
    void invariantSet_filteredSelect() {
        assertViolationRow("context Company inv Probe: self.employees->select(e | e.remote = false)->size() >= 0",
                "valueSet_filteredSelect", schema(), snapshot());
    }

    @Test
    void invariantBag_collectRoles() {
        assertViolationRow("context Company inv Probe: self.employees->collect(e | e.role)->includes('Engineer')",
                "valueBag_collectRoles", schema(), snapshot());
    }

    @Test
    void invariantScalar_booleanExpression() {
        assertViolationRow("context Company inv Probe: self.employees->select(e | false)->notEmpty()",
                "valueScalar_booleanExpression", schema(), snapshot());
    }
}
