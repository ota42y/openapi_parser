class OpenAPIParser::SchemaValidator
  class ObjectValidator < Base
    include ::OpenAPIParser::SchemaValidator::Enumable
    include ::OpenAPIParser::SchemaValidator::PropertiesNumber

    EMPTY_HASH = {}.freeze
    EMPTY_ARRAY = [].freeze

    # @param [Hash] value
    # @param [OpenAPIParser::Schemas::Schema] schema
    # @param [Boolean] parent_all_of true if component is nested under allOf
    # @param [String, nil] discriminator_property_name discriminator.property_name to ignore checking additional_properties
    def coerce_and_validate(value, schema, parent_all_of: false, parent_discriminator_schemas: EMPTY_ARRAY, discriminator_property_name: nil)
      return OpenAPIParser::ValidateError.build_error_result(value, schema) unless value.kind_of?(Hash)

      additional_properties = schema.additional_properties

      remaining_keys = value.keys

      if schema.discriminator && schema.root.use_legacy_all_of_discriminator? && !parent_discriminator_schemas.include?(schema)
        return validate_discriminator_schema(
          schema.discriminator,
          value,
          parent_discriminator_schemas: parent_discriminator_schemas + [schema]
        )
      else
        remaining_keys.delete('discriminator')
      end

      property_names_error = check_property_names(value, schema)
      return [nil, property_names_error] if property_names_error

      coerced_values = {} if @coerce_value
      err = validate_properties(value, schema, remaining_keys, coerced_values, parent_all_of)
      return [nil, err] if err

      remaining_keys.delete(discriminator_property_name) if discriminator_property_name

      if !remaining_keys.empty? && !parent_all_of && !additional_properties
        # If object is nested in all of, the validation is already done in allOf validator. Or if
        # additionalProperties are defined, we will validate using that
        return [nil, OpenAPIParser::NotExistPropertyDefinition.new(remaining_keys, schema.object_reference)]
      end
      missing_keys = schema.required&.reject { |key| value.key?(key) }
      return [nil, OpenAPIParser::NotExistRequiredKey.new(missing_keys.uniq, schema.object_reference)] if missing_keys && !missing_keys.empty?

      dependent_required_error = check_dependent_required(value, schema)
      return [nil, dependent_required_error] if dependent_required_error

      value.merge!(coerced_values) if coerced_values

      value, err = check_enum_include(value, schema)
      return [nil, err] if err

      dependent_schemas_error = check_dependent_schemas(value, schema)
      return [nil, dependent_schemas_error] if dependent_schemas_error

      check_properties_number(value, schema)
    end

    private

    ADDITIONAL_PROPERTIES = 'additionalProperties'.freeze

    # Check each property value with the schemas for its name, and remove
    # the names that a schema covers from remaining_keys.
    # The values are other values, so recording for unevaluatedProperties
    # stops while they are checked. The names they cover are recorded instead.
    # @param [Hash, nil] coerced_values gets the coerced values when coerce_value is on
    # @return [OpenAPIParser::OpenAPIError, nil]
    def validate_properties(value, schema, remaining_keys, coerced_values, parent_all_of)
      properties = schema.properties || EMPTY_HASH
      pattern_properties = schema.pattern_properties
      additional_properties = schema.additional_properties
      record = validatable&.suspend_unevaluated
      record.add_all_properties if record && additional_properties_evaluated?(schema)

      value.each do |name, v|
        property_schemas = property_schemas(name, properties, pattern_properties)
        coerced, err = if property_schemas
                         remaining_keys.delete(name)
                         record&.add_property(name)
                         validate_property(v, property_schemas)
                       # TODO: better handling for parent_all_of with additional_properties
                       elsif !parent_all_of && additional_properties.is_a?(OpenAPIParser::Schemas::Schema)
                         remaining_keys.delete(name)
                         validatable.validate_schema(v, additional_properties)
                       else
                         [v, nil]
                       end

        return err if err

        coerced_values[name] = coerced if coerced_values
      end
      nil
    ensure
      validatable&.resume_unevaluated(record)
    end

    # 3.1: `additionalProperties` evaluates every other property when it is given
    # and is not false. In an allOf member this includes a schema, although the
    # values are not checked with it there (the TODO in validate_properties).
    def additional_properties_evaluated?(schema)
      return false unless schema.raw_schema.is_a?(Hash)

      additional_properties = schema.raw_schema[ADDITIONAL_PROPERTIES]
      !additional_properties.nil? && additional_properties != false
    end

    # Property names are always strings, so they are checked without coercion.
    # A name like "5" does not become 5 for `propertyNames: { type: integer }`.
    # @return [OpenAPIParser::OpenAPIError, nil]
    def check_property_names(value, schema)
      property_names = schema.property_names
      return unless property_names

      validator = OpenAPIParser::SchemaValidator.new(nil, property_names, OpenAPIParser::SchemaValidator::Options.new)
      value.each_key do |name|
        _, err = validator.validate_schema(name, property_names)
        return err if err
      end
      nil
    end

    # The schemas in `properties` and `patternProperties` for a property.
    # @param [String] name
    # @param [Hash{String => OpenAPIParser::Schemas::Schema}] properties
    # @param [Hash{String => OpenAPIParser::Schemas::Schema}, nil] pattern_properties
    # @return [OpenAPIParser::Schemas::Schema, Array<OpenAPIParser::Schemas::Schema>, nil]
    #   one schema, several schemas, or nil when no schema applies
    def property_schemas(name, properties, pattern_properties)
      property_schema = properties[name]
      return property_schema if pattern_properties.nil? || pattern_properties.empty?

      schemas = [property_schema, *matching_pattern_schemas(name, pattern_properties)].compact
      schemas.empty? ? nil : schemas
    end

    # @param [String] name
    # @param [Hash{String => OpenAPIParser::Schemas::Schema}] pattern_properties
    # @return [Array<OpenAPIParser::Schemas::Schema>] the schemas whose pattern matches the name
    def matching_pattern_schemas(name, pattern_properties)
      # Same regular expression handling as the pattern keyword (StringValidator#pattern_validate)
      pattern_properties.select { |pattern, _| name =~ regexp(pattern) }.values
    end

    # Check the value against each schema in turn, passing on the coerced value.
    # @param [OpenAPIParser::Schemas::Schema, Array<OpenAPIParser::Schemas::Schema>] schemas
    # @return [Array] coerced value and error
    def validate_property(value, schemas)
      return validatable.validate_schema(value, schemas) unless schemas.is_a?(Array)

      validatable.validate_schemas_in_order(value, schemas)
    end

    # @return [OpenAPIParser::NotExistDependentRequiredKey, nil]
    def check_dependent_required(value, schema)
      dependent_required = schema.dependent_required
      return unless dependent_required.is_a?(Hash)

      dependent_required.each do |property, keys|
        next unless value.key?(property) && keys.is_a?(Array)

        missing_keys = keys.reject { |key| value.key?(key) }
        next if missing_keys.empty?

        return OpenAPIParser::NotExistDependentRequiredKey.new(property, missing_keys, schema.object_reference)
      end
      nil
    end

    # Each subschema applies to the whole object when the object has its property.
    # The nested validation updates the same Hash, so coerced values stay in it.
    # @return [OpenAPIParser::OpenAPIError, nil]
    def check_dependent_schemas(value, schema)
      dependent_schemas = schema.dependent_schemas
      return unless dependent_schemas.is_a?(Hash)

      dependent_schemas.each do |property, sub_schema|
        next unless value.key?(property)

        _, err = validatable.validate_schema(value, sub_schema)
        return err if err
      end
      nil
    end
  end
end
