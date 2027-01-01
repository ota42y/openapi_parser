class OpenAPIParser::SchemaValidator
  class ArrayValidator < Base
    include ::OpenAPIParser::SchemaValidator::Enumable

    # @param [Array] value
    # @param [OpenAPIParser::Schemas::Schema] schema
    def coerce_and_validate(value, schema, **_keyword_args)
      return OpenAPIParser::ValidateError.build_error_result(value, schema) unless value.kind_of?(Array)

      value, err = validate_max_min_items(value, schema)
      return [nil, err] if err

      value, err = validate_unique_items(value, schema)
      return [nil, err] if err

      value, err = validate_contains(value, schema)
      return [nil, err] if err

      coerced_values = [] if @coerce_value
      err = validate_items(value, schema, coerced_values)
      return [nil, err] if err

      value.each_index { |idx| value[idx] = coerced_values[idx] } if @coerce_value

      check_enum_include(value, schema)
    end

    def validate_max_min_items(value, schema)
      return [nil, OpenAPIParser::MoreThanMaxItems.new(value, schema.object_reference)] if schema.maxItems && value.length > schema.maxItems
      return [nil, OpenAPIParser::LessThanMinItems.new(value, schema.object_reference)] if schema.minItems && value.length < schema.minItems

      [value, nil]
    end

    def validate_unique_items(value, schema)
      return [nil, OpenAPIParser::NotUniqueItems.new(value, schema.object_reference)] if schema.uniqueItems && value.length != validatable.json_form(value).uniq.length

      [value, nil]
    end

    # 3.1: `contains` counts the items valid against its schema.
    # The count must be at least `minContains` and at most `maxContains`.
    # Without `minContains`, at least one item must match.
    # It only checks the items, so the values it coerces are dropped.
    def validate_contains(value, schema)
      contains_schema = schema.contains
      return [value, nil] unless contains_schema.is_a?(OpenAPIParser::Schemas::Schema)

      count = count_contains(value, contains_schema)

      min = schema.minContains
      max = schema.maxContains
      return [nil, OpenAPIParser::MoreThanMaxContains.new(value, schema.object_reference)] if non_negative_integer?(max) && count > max
      return [nil, OpenAPIParser::LessThanMinContains.new(value, schema.object_reference)] if non_negative_integer?(min) && count < min
      return [nil, OpenAPIParser::NotContains.new(value, schema.object_reference)] if count.zero? && !non_negative_integer?(min)

      [value, nil]
    end

    # 3.1: prefixItems positionally validates the leading N elements.
    # Elements past the prefix fall back to schema.items, matching how
    # JSON Schema 2020-12 layers the two keywords.
    # The items are other values, so recording for unevaluatedItems stops
    # while they are checked. The offsets they cover are recorded instead.
    # @param [Array, nil] coerced_values gets the coerced items when coerce_value is on
    # @return [OpenAPIParser::OpenAPIError, nil]
    def validate_items(value, schema, coerced_values)
      prefix_schemas = schema.prefix_items || []
      items_schema = schema.items
      record = validatable.suspend_unevaluated
      value.each_with_index do |v, idx|
        coerced, err = validatable.validate_schema(v, prefix_schemas[idx] || items_schema)
        return err if err

        coerced_values << coerced if coerced_values
      end
      record_evaluated_items(record, value, prefix_schemas, items_schema) if record
      nil
    ensure
      validatable.resume_unevaluated(record)
    end

    # The number of items valid against the schema of `contains`.
    # 3.1: it evaluates those items. They are other values, so recording for
    # unevaluatedItems stops while they are checked.
    def count_contains(value, contains_schema)
      record = validatable.suspend_unevaluated
      value.each_index.count do |idx|
        _, err = validatable.validate_trial(value[idx], contains_schema)
        record&.add_item(idx) if err.nil?
        err.nil?
      end
    ensure
      validatable.resume_unevaluated(record)
    end

    # 3.1: `prefixItems` evaluates the items it covers, and `items` the rest.
    def record_evaluated_items(record, value, prefix_schemas, items_schema)
      return record.add_all_items if items_schema

      [prefix_schemas.size, value.size].min.times { |idx| record.add_item(idx) }
    end

    # JSON Schema counts a number with a zero fractional part, like 2.0, as an integer.
    def non_negative_integer?(number)
      number.is_a?(Numeric) && number.finite? && number >= 0 && number == number.to_i
    end
  end
end
