MATCH (r:Relation)
WHERE NOT EXISTS {
  MATCH (r)-[:ATTRS]->(:RELAttribute)
}
RETURN r.id AS violationId
