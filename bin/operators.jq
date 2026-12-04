# Validates the operator data Morphia ships in its javadoc jar (resources/operators.json) before the operator-table
# shortcode renders it: everything the shortcode builds a link from must be there.
def strings: type == "array" and all(.[]; type == "string" and length > 0);

.schemaVersion == 1
and (.commit | type == "string" and length > 0)
and ([.types.expressions, .types.stages, .types.filters, .types.updates]
     | all(.[]; type == "array" and length > 0
           and all(.[];
                   (.operator | type == "string" and length > 0)
                   and (.manual | type == "array" and all(.[]; .url | type == "string" and length > 0))
                   and (.members | type == "array" and length > 0
                        and all(.[]; (.label | type == "string" and length > 0) and (.javadoc | type == "string" and length > 0)))
                   and (.tests | strings or . == []))))
