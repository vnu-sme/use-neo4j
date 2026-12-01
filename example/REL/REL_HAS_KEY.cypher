MATCH (r:Relation)
OPTIONAL MATCH (r)-[:ATTRS]->(a:RELAttribute)
WITH r, collect(a) AS attrs
WHERE NOT any(x IN attrs WHERE coalesce(x.isKey = true, false))
RETURN r.id AS violationId
