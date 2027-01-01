# validate AllOf schema
class OpenAPIParser::SchemaValidator
  class AllOfValidator < Base
    # coerce and validate value
    # @param [Object] value
    # @param [OpenAPIParser::Schemas::Schema] schema
    def coerce_and_validate(value, schema, **keyword_args)
      if value.nil? && legacy_nullable?(schema)
        return [value, nil]
      end

      # if any schema return error, it's not a valid all_of
      # Members with `type` go first, so that the other members see the coerced value.
      typed_members, untyped_members = schema.all_of.partition(&:type)
      validatable.validate_schemas_in_order(
        value,
        typed_members + untyped_members,
        all_of_scope: scope(schema),
        parent_discriminator_schemas: keyword_args[:parent_discriminator_schemas] || []
      )
    end

    private

      # From 3.1, additionalProperties only sees its own schema, as in JSON Schema.
      # @return [OpenAPIParser::SchemaValidator::AllOfScope, nil]
      def scope(schema)
        return if schema.root.use_3_1_features?

        @definitions ||= {}.compare_by_identity
        AllOfScope.new(@definitions[schema] ||= AllOfScope::Definitions.new(schema))
      end
  end
end
