MATCH (r:Relation)
OPTIONAL MATCH (r)-[:ATTRS]->(a:RELAttribute)
WITH r, collect(a) AS attrs
WHERE NOT any(x IN attrs WHERE x.isKey)
RETURN r.id AS violationId
