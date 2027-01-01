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
      # We need to store the reference to all of, so we can perform strict check on allowed properties
      # From 3.1, additionalProperties only sees its own schema, as in JSON Schema.
      parent_all_of = !schema.root.use_3_1_features?
      coerced, err = validatable.validate_schemas_in_order(
        value,
        typed_members + untyped_members,
        parent_all_of: parent_all_of,
        parent_discriminator_schemas: keyword_args[:parent_discriminator_schemas] || []
      )
      return [nil, err] if err
      return [coerced, nil] unless parent_all_of

      # If there are nested additionalProperties, we allow not defined extra properties and lean on the specific
      # additionalProperties validation.
      # If this is not allOf having array of objects inside, but e.g. having another anyOf/oneOf nested,
      # the properties are not checked here either.
      return [coerced, nil] if schema.all_of.any? { |s| s.type != "object" || s.additional_properties }

      remaining_keys = value.kind_of?(Hash) ? value.keys : []
      schema.all_of.each do |s|
        remaining_keys -= (s.properties || {}).keys
        patterns        = (s.pattern_properties || {}).keys
        remaining_keys  = remaining_keys.reject { |key| patterns.any? { |pattern| key =~ regexp(pattern) } }
      end
      return [nil, OpenAPIParser::NotExistPropertyDefinition.new(remaining_keys, schema.object_reference)] unless remaining_keys.empty?

      [coerced, nil]
    end
  end
end
