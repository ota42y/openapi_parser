# TODO: support 'xml', 'externalDocs'
# TODO: support extended property

module OpenAPIParser::Schemas
  class Schema < Base
    # @!attribute [r] title
    #   @return [String, nil]
    # @!attribute [r] pattern
    #   @return [String, nil] regexp
    # @!attribute [r] pattern
    #   @return [String, nil] regexp
    # @!attribute [r] description
    #   @return [String, nil]
    # @!attribute [r] format
    #   @return [String, nil]
    # @!attribute [r] type
    #   @return [String, nil] multiple types doesn't supported in OpenAPI3

    # @!attribute [r] maximum
    #   @return [Float, nil]
    # @!attribute [r] multipleOf
    #   @return [Float, nil]

    # @!attribute [r] maxLength
    #   @return [Integer, nil]
    # @!attribute [r] minLength
    #   @return [Integer, nil]
    # @!attribute [r] maxItems
    #   @return [Integer, nil]
    # @!attribute [r] minItems
    #   @return [Integer, nil]
    # @!attribute [r] maxContains
    #   @return [Integer, nil]
    # @!attribute [r] minContains
    #   @return [Integer, nil]
    # @!attribute [r] maxProperties
    #   @return [Integer, nil]
    # @!attribute [r] minProperties
    #   @return [Integer, nil]

    # @!attribute [r] exclusiveMaximum
    #   @return [Boolean, nil]
    # @!attribute [r] exclusiveMinimum
    #   @return [Boolean, nil]
    # @!attribute [r] uniqueItems
    #   @return [Boolean, nil]
    # @!attribute [r] nullable
    #   @return [Boolean, nil]
    # @!attribute [r] deprecated
    #   @return [Boolean, nil]

    # @!attribute [r] required
    #   @return [Array<String>, nil] at least one item included

    # @!attribute [r] enum
    #   @return [Array, nil] any type array

    # @!attribute [r] default
    #   @return [Object, nil]

    # @!attribute [r] example
    #   @return [Object, nil]

    openapi_attr_values :title, :multipleOf,
                        :maximum, :exclusiveMaximum, :minimum, :exclusiveMinimum,
                        :maxLength, :minLength,
                        :pattern,
                        :maxItems, :minItems, :uniqueItems,
                        :maxContains, :minContains,
                        :maxProperties, :minProperties,
                        :required, :enum,
                        :description,
                        :format,
                        :default,
                        :type,
                        :nullable,
                        :example,
                        :deprecated,
                        :const,
                        :contentMediaType,
                        :contentEncoding

    # @!attribute [r] read_only
    #   @return [Boolean, nil]
    openapi_attr_value :read_only, schema_key: :readOnly

    # @!attribute [r] write_only
    #   @return [Boolean, nil]
    openapi_attr_value :write_only, schema_key: :writeOnly

    # @!attribute [r] dependent_required
    #   @return [Hash{String => Array<String>}, nil]
    openapi_attr_value :dependent_required, schema_key: :dependentRequired

    # @!attribute [r] all_of
    #   @return [Array<Schema, Reference>, nil]
    openapi_attr_list_object :all_of, Schema, reference: true, schema_key: :allOf

    # @!attribute [r] one_of
    #   @return [Array<Schema, Reference>, nil]
    openapi_attr_list_object :one_of, Schema, reference: true, schema_key: :oneOf

    # @!attribute [r] any_of
    #   @return [Array<Schema, Reference>, nil]
    openapi_attr_list_object :any_of, Schema, reference: true, schema_key: :anyOf

    # @!attribute [r] not
    #   @return [Schema, nil]
    openapi_attr_object :not, Schema, reference: true

    # @!attribute [r] property_names
    #   @return [Schema, nil]
    openapi_attr_object :property_names, Schema, reference: true, schema_key: :propertyNames

    # @!attribute [r] if_schema
    #   @return [Schema, nil] `if` (OpenAPI 3.1+)
    openapi_attr_object :if_schema, Schema, reference: true, schema_key: :if

    # @!attribute [r] then_schema
    #   @return [Schema, nil] `then` (OpenAPI 3.1+)
    openapi_attr_object :then_schema, Schema, reference: true, schema_key: :then

    # @!attribute [r] else_schema
    #   @return [Schema, nil] `else` (OpenAPI 3.1+)
    openapi_attr_object :else_schema, Schema, reference: true, schema_key: :else

    # @!attribute [r] items
    #   @return [Schema, nil]
    openapi_attr_object :items, Schema, reference: true

    # @!attribute [r] contains
    #   @return [Schema, nil] an array must have items valid against it (OpenAPI 3.1+)
    openapi_attr_object :contains, Schema, reference: true

    # @!attribute [r] prefix_items
    #   @return [Array<Schema>, nil] tuple-style positional schemas (OpenAPI 3.1+)
    openapi_attr_list_object :prefix_items, Schema, reference: true, schema_key: :prefixItems

    # @!attribute [r] content_schema
    #   @return [Schema, nil] schema describing the content payload (OpenAPI 3.1+)
    openapi_attr_object :content_schema, Schema, reference: true, schema_key: :contentSchema

    # @!attribute [r] properties
    #   @return [Hash{String => Schema}, nil]
    openapi_attr_hash_object :properties, Schema, reference: true

    # @!attribute [r] pattern_properties
    #   @return [Hash{String => Schema}, nil] schemas for properties whose names match the regular expression keys (OpenAPI 3.1+)
    openapi_attr_hash_object :pattern_properties, Schema, reference: true, schema_key: :patternProperties

    # @!attribute [r] defs
    #   @return [Hash{String => Schema}, nil] reusable schemas for `$ref` (OpenAPI 3.1+)
    openapi_attr_hash_object :defs, Schema, reference: true, schema_key: :$defs

    # @!attribute [r] dependent_schemas
    #   @return [Hash{String => Schema}, nil] schemas that apply when the object has the property (OpenAPI 3.1+)
    openapi_attr_hash_object :dependent_schemas, Schema, reference: true, schema_key: :dependentSchemas

    # @!attribute [r] unevaluated_properties
    #   @return [Schema, nil] schema for the properties that no other keyword evaluated (OpenAPI 3.1+)
    openapi_attr_object :unevaluated_properties, Schema, reference: true, schema_key: :unevaluatedProperties

    # @!attribute [r] unevaluated_items
    #   @return [Schema, nil] schema for the items that no other keyword evaluated (OpenAPI 3.1+)
    openapi_attr_object :unevaluated_items, Schema, reference: true, schema_key: :unevaluatedItems

    # @!attribute [r] discriminator
    #   @return [Discriminator, nil]
    openapi_attr_object :discriminator, Discriminator

    # @!attribute [r] additional_properties
    #   @return [Boolean, Schema, Reference, nil]
    openapi_attr_object :additional_properties, Schema, reference: true, allow_data_type: true, schema_key: :additionalProperties
    # additional_properties have default value
    # we should add default value feature in openapi_attr_object method, but we need temporary fix so override attr_reader
    remove_method :additional_properties
    def additional_properties
      @additional_properties.nil? ? true : @additional_properties
    end

    # 3.1: a boolean schema (`true` / `false`) has no keywords to load.
    def load_data
      return super if raw_schema.is_a?(::Hash)

      @_openapi_all_child_objects = {}
      nil
    end
  end
end
