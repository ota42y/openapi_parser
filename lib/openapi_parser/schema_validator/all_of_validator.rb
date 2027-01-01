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
        all_of_scope: scope(value, schema, **keyword_args),
        parent_discriminator_schemas: keyword_args[:parent_discriminator_schemas] || []
      )
    end

    private

      # The outermost allOf makes the scope, and the allOf inside it share it.
      # A oneOf member does not get it, since it must match or fail by itself.
      # From 3.1, additionalProperties only sees its own schema, as in JSON Schema.
      # @return [OpenAPIParser::SchemaValidator::AllOfScope, nil]
      def scope(value, schema, all_of_scope: nil, parent_discriminator_schemas: [], discriminator_property_name: nil)
        return if schema.root.use_3_1_features?
        return all_of_scope if all_of_scope

        names = parent_discriminator_schemas.map { |parent| parent.discriminator&.property_name }
        definitions = definitions_of(schema)
        # The members can coerce the discriminator property before the children are needed.
        value = value.dup if @coerce_value && !definitions.child_discriminators.empty?
        AllOfScope.new(definitions, [*names, discriminator_property_name].compact) { find_children(value, schema) }
      end

      # @return [AllOfScope::Definitions]
      def definitions_of(schema)
        @definitions ||= {}.compare_by_identity
        @definitions[schema] ||= AllOfScope::Definitions.new(schema)
      end

      # Before 3.0.4, the discriminator of a parent picks a child, which can be a parent too.
      # @return [Array<AllOfScope::Definitions>]
      def find_children(value, schema)
        found = {}.compare_by_identity
        found[schema] = definitions_of(schema)
        discriminators = found[schema].child_discriminators.dup
        while (discriminator = discriminators.shift)
          root = discriminator.root
          _, child = resolve_discriminator_schema(discriminator, value, nil) { |target| root.find_object(target) }
          next if child.nil? || found.key?(child)

          found[child] = definitions_of(child)
          discriminators.concat(found[child].child_discriminators)
        end
        found.values.drop(1)
      end
  end
end
