class OpenAPIParser::SchemaValidator
  class AnyOfValidator < Base
    # @param [Object] value
    # @param [OpenAPIParser::Schemas::Schema] schema
    def coerce_and_validate(value, schema, **_keyword_args)
      if value.nil? && legacy_nullable?(schema)
        return [value, nil]
      end
      discriminator = schema.discriminator
      if discriminator && value.is_a?(Hash) && !schema.root.use_3_1_features?
        return validate_discriminator_schema(discriminator, value, candidate_schemas: schema.any_of)
      end

      errors = {} if discriminator
      schema.any_of.each_with_index do |s, idx|
        coerced, err = validatable.validate_trial(value, s)
        if err.nil?
          # Before adopt, so that the other members see the original value.
          record_passed_members(value, schema, idx)
          return [validatable.adopt(value, coerced), nil]
        end

        errors[s] = err if errors
      end
      error = discriminator_member_error(discriminator, value, errors) if errors
      [nil, error || OpenAPIParser::NotAnyOf.new(value, schema.object_reference)]
    end

    private

      # 3.1: for unevaluatedProperties and unevaluatedItems, every member that
      # passes counts, not only the first. The others are only tried, so the
      # value is not changed.
      def record_passed_members(value, schema, first)
        return unless validatable.unevaluated_record

        schema.any_of.drop(first + 1).each { |s| validatable.validate_trial(value, s) }
      end
  end
end
