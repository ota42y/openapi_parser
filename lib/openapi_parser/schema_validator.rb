require_relative 'schema_validator/options'
require_relative 'schema_validator/enumable'
require_relative 'schema_validator/minimum_maximum'
require_relative 'schema_validator/multiple_of'
require_relative 'schema_validator/properties_number'
require_relative 'schema_validator/base'
require_relative 'schema_validator/unevaluated'
require_relative 'schema_validator/all_of_scope'
require_relative 'schema_validator/string_validator'
require_relative 'schema_validator/integer_validator'
require_relative 'schema_validator/float_validator'
require_relative 'schema_validator/boolean_validator'
require_relative 'schema_validator/object_validator'
require_relative 'schema_validator/array_validator'
require_relative 'schema_validator/any_of_validator'
require_relative 'schema_validator/all_of_validator'
require_relative 'schema_validator/one_of_validator'
require_relative 'schema_validator/if_then_else_validator'
require_relative 'schema_validator/nil_validator'
require_relative 'schema_validator/type_mismatch_validator'
require_relative 'schema_validator/unspecified_type_validator'

class OpenAPIParser::SchemaValidator
  # validate value by schema
  # this module for SchemaValidators::Base
  # @param [Object] value
  # @param [OpenAPIParser::Schemas::Schema] schema
  module Validatable
    def validate_schema(value, schema, **keyword_args)
      raise 'implement'
    end

    # validate integer value by schema
    # this method use from float_validator because number allow float and integer
    # @param [Object] _value
    # @param [OpenAPIParser::Schemas::Schema] _schema
    def validate_integer(_value, _schema)
      raise 'implement'
    end
  end

  include Validatable

  # Types to pick from for a schema without `type`. integer comes before
  # number so that an Integer is checked as an integer.
  VALUE_TYPES = %w[object array string integer number boolean].freeze
  CONST_KEY = 'const'.freeze

  class << self
    # validate schema data
    # @param [Hash] value
    # @param [OpenAPIParser::Schemas:v:Schema]
    # @param [OpenAPIParser::SchemaValidator::Options] options
    # @return [Object] coerced or original params
    def validate(value, schema, options)
      new(value, schema, options).validate_data
    end

    # @param [Object] value
    # @return [Boolean] whether the value is one of the JSON types. A coerced
    #   value of another class, like DateTime, is not.
    def json_value?(value)
      case value
      when Hash, Array, String, Numeric, true, false, nil then true
      else false
      end
    end
  end

  # @param [Hash] value
  # @param [OpenAPIParser::Schemas::Schema] schema
  # @param [OpenAPIParser::SchemaValidator::Options] options
  def initialize(value, schema, options)
    @value = value
    @schema = schema
    @allow_empty_date_and_datetime = options.allow_empty_date_and_datetime
    @coerce_value = options.coerce_value
    @datetime_coerce_class = options.datetime_coerce_class
    @date_coerce_class = options.date_coerce_class
    # 3.1: what the checks of the current unevaluatedProperties / unevaluatedItems owner recorded
    @unevaluated_record = nil
    @entering_owner = nil
    # The strings that the coerced dates came from
    @json_values = nil
  end

  # execute validate data
  # @return [Object] coerced or original params
  def validate_data
    coerced, err = validate_schema(@value, @schema)
    raise err if err

    coerced
  end

  # validate value eby schema
  # @param [Object] value
  # @param [OpenAPIParser::Schemas::Schema] schema
  def validate_schema(value, schema, **keyword_args)
    return [value, nil] unless schema

    # Keywords check JSON values, so a DateTime from an earlier check of the
    # same property is checked as the String it came from.
    if @json_values&.key?(value)
      _, err = validate_schema(@json_values[value], schema, **keyword_args)
      return err ? [nil, err] : [value, nil]
    end

    if schema.is_a?(OpenAPIParser::Schemas::SchemaWithRef)
      return validate_unevaluated_owner(value, schema, **keyword_args) if unevaluated_owner?(schema.ref_siblings) && !entering_owner?(schema)

      return validate_schema_with_ref(value, schema, **keyword_args)
    end
    # 3.1: a schema with unevaluatedProperties or unevaluatedItems
    return validate_unevaluated_owner(value, schema, **keyword_args) if unevaluated_owner?(schema) && !entering_owner?(schema)

    if schema.respond_to?(:raw_schema)
      raw_schema = schema.raw_schema
      # 3.1: a boolean schema accepts (`true`) or rejects (`false`) any value,
      # including null.
      return [value, nil] if raw_schema == true
      return [nil, OpenAPIParser::FalseSchemaError.new(schema.object_reference)] if raw_schema == false

      # 3.1: `const` pins the value to exactly that constant. Checked before
      # type dispatch so it applies uniformly across primitives. Detection
      # uses raw_schema so an intentional `const: null` is honored.
      if raw_schema.is_a?(Hash) && raw_schema.key?(CONST_KEY) && json_form(value) != schema.const
        return [nil, OpenAPIParser::ValidateError.new(value, "const #{schema.const.inspect}", schema.object_reference)]
      end
    end

    # `not` rejects a value that is valid against its schema.
    if schema.respond_to?(:not) && schema.not.is_a?(OpenAPIParser::Schemas::Schema)
      _, not_error = validate_trial(value, schema.not, keep: false)
      return [nil, OpenAPIParser::NotSchemaMatched.new(value, schema.not.object_reference)] unless not_error
    end

    return validate_composition(value, schema, **keyword_args) if composition_validators(schema).any?

    validate_without_composition(value, schema, **keyword_args)
  end

  # 3.1: the property names and item offsets evaluated for the value being
  # checked, while a schema with unevaluatedProperties or unevaluatedItems
  # applies to it. nil when no such schema applies to the value.
  # @return [OpenAPIParser::SchemaValidator::Unevaluated::Evaluated, nil]
  attr_reader :unevaluated_record

  # 3.1: stop recording while the properties or items of the value are
  # checked, since they are other values. Pass the result to resume_unevaluated.
  # @return [OpenAPIParser::SchemaValidator::Unevaluated::Evaluated, nil]
  def suspend_unevaluated
    record = @unevaluated_record
    @unevaluated_record = nil
    record
  end

  # @param [OpenAPIParser::SchemaValidator::Unevaluated::Evaluated, nil] record
  def resume_unevaluated(record)
    @unevaluated_record = record
  end

  # validate integer value by schema
  # this method use from float_validator because number allow float and integer
  # @param [Object] value
  # @param [OpenAPIParser::Schemas::Schema] schema
  def validate_integer(value, schema)
    integer_validator.coerce_and_validate(value, schema)
  end

  # @param [Object] value
  # @param [OpenAPIParser::Schemas::Schema] schema
  # @return [Boolean] whether the value is valid as it is, without coerce_value
  def valid_without_coercion?(value, schema)
    @validator_without_coercion ||= self.class.new(value, schema, Options.new(allow_empty_date_and_datetime: @allow_empty_date_and_datetime))
    @validator_without_coercion.json_values = @json_values
    _value, err = @validator_without_coercion.validate_schema(value, schema)
    err.nil?
  end

  # Remember the JSON value that a coerced value of another class, like
  # DateTime, came from.
  # @param [Object] coerced
  # @param [String] json_value
  def remember_json_value(coerced, json_value)
    (@json_values ||= {}.compare_by_identity)[coerced] = json_value
  end

  # The value to compare as a whole, for `const`, `enum` and `uniqueItems`.
  # Values like DateTime in it are changed back to the JSON values.
  # @param [Object] value
  # @return [Object]
  def json_form(value)
    return value unless @json_values

    case value
    when Hash then value.to_h { |name, v| [name, json_form(v)] }
    when Array then value.map { |v| json_form(v) }
    else @json_values.fetch(value, value)
    end
  end

  # Run the steps in order, each with the value coerced by the steps before it.
  # Keywords check JSON values. A coerced value of another class, like DateTime,
  # is only the output form, so the later steps check the original value.
  # @param [Object] value
  # @param [Array<Proc>] steps each takes a value and returns coerced value and error
  # @return [Array] coerced value and error
  def validate_in_order(value, steps)
    each_in_order(value, steps) { |input, step| step.call(input) }
  end

  # validate_in_order for schemas, each checked with validate_schema.
  # @param [Object] value
  # @param [Array<OpenAPIParser::Schemas::Schema>] schemas
  # @return [Array] coerced value and error
  def validate_schemas_in_order(value, schemas, **keyword_args)
    each_in_order(value, schemas) { |input, s| validate_schema(input, s, **keyword_args) }
  end

  # Validate a value with a check that can fail without failing the whole
  # value, like an `anyOf` member. With coerce_value, the check runs on a copy
  # of the Hashes and Arrays in the value, so a failed check leaves the value
  # unchanged. Pass the result of the check that is used to adopt.
  # 3.1: while an unevaluatedProperties / unevaluatedItems owner is checked,
  # the check records what it evaluated into an Evaluated of its own, added
  # to the current one only when it passes and `keep` is true.
  # @param [Object] value
  # @param [OpenAPIParser::Schemas::Schema] schema
  # @param [Boolean] keep false for a check whose results never count, like `not`
  # @return [Array] coerced value and error
  def validate_trial(value, schema, keep: true)
    outer = @unevaluated_record
    @unevaluated_record = Unevaluated::Evaluated.new if outer
    coerced, err = @coerce_value ? validate_schema(copy_containers(value), schema) : validate_schema(value, schema)
    outer.merge!(@unevaluated_record) if outer && keep && err.nil?
    [coerced, err]
  ensure
    @unevaluated_record = outer
  end

  # Write the result of a used trial back into the value, as a passed check
  # does without a trial. Other values are returned as they are.
  # @param [Object] value the value given to validate_trial
  # @param [Object] coerced the value returned by validate_trial
  # @return [Object] the value to return
  def adopt(value, coerced)
    return coerced unless @coerce_value

    if (value.is_a?(Hash) && coerced.is_a?(Hash)) || (value.is_a?(Array) && coerced.is_a?(Array))
      value.replace(coerced)
    else
      coerced
    end
  end

  protected

    attr_writer :json_values

  private

    # The loop of validate_in_order. The block checks the input with an item
    # and returns coerced value and error.
    # @return [Array] coerced value and error
    def each_in_order(value, items)
      current = value
      items.each do |item|
        current_is_json = OpenAPIParser::SchemaValidator.json_value?(current)
        returned, err = yield(current_is_json ? current : value, item)
        return [nil, err] if err

        current = returned if current_is_json
      end
      [current, nil]
    end

    # Copy the Hashes and Arrays at every level with dup, which keeps their
    # classes. Other values are shared, because coercion replaces them rather
    # than changing them.
    def copy_containers(value)
      case value
      when Hash
        copy = value.dup
        value.each { |k, v| copy[k] = copy_containers(v) }
        copy
      when Array
        copy = value.dup
        value.each_with_index { |v, i| copy[i] = copy_containers(v) }
        copy
      else
        value
      end
    end

    # `$ref` and the keywords next to it both apply. The one with `type` goes first,
    # so that the other sees the coerced value.
    # @return [Array] coerced value and error
    def validate_schema_with_ref(value, schema, **keyword_args)
      target = schema.ref_target
      siblings = schema.ref_siblings
      # unevaluatedProperties and unevaluatedItems next to `$ref` are checked
      # for the whole schema, so that they see what `$ref` evaluated.
      return validate_ref_siblings(value, siblings, **keyword_args) unless target.is_a?(OpenAPIParser::Schemas::Schema)

      schemas = [target, siblings].partition(&:type).flatten
      each_in_order(value, schemas) do |input, s|
        s.equal?(siblings) ? validate_ref_siblings(input, s, **keyword_args) : validate_schema(input, s, **keyword_args)
      end
    end

    # @return [Array] coerced value and error
    def validate_ref_siblings(value, siblings, **keyword_args)
      @entering_owner = siblings if unevaluated_owner?(siblings)
      validate_schema(value, siblings, **keyword_args)
    end

    # @param [OpenAPIParser::Schemas::Schema] schema
    def unevaluated_owner?(schema)
      !(schema.unevaluated_properties.nil? && schema.unevaluated_items.nil?)
    end

    # The owner itself is checked with validate_schema once more, without
    # starting another check of unevaluatedProperties and unevaluatedItems.
    def entering_owner?(schema)
      return false unless @entering_owner.equal?(schema)

      @entering_owner = nil
      true
    end

    # 3.1: check the other keywords while recording what they evaluate, then
    # the properties and items that they did not evaluate. When it passes,
    # the owner has evaluated them all, for an owner outside it for the same value.
    # @return [Array] coerced value and error
    def validate_unevaluated_owner(value, schema, **keyword_args)
      outer = @unevaluated_record
      record = Unevaluated::Evaluated.new
      @unevaluated_record = record
      @entering_owner = schema
      coerced, err = validate_schema(value, schema, **keyword_args)
      return [nil, err] if err

      @unevaluated_record = nil
      coerced, err = check_unevaluated(value, coerced, schema, record)
      outer&.merge!(record) unless err
      [coerced, err]
    ensure
      @unevaluated_record = outer
    end

    # @return [Array] coerced value and error
    def check_unevaluated(value, coerced, schema, record)
      owner = schema.is_a?(OpenAPIParser::Schemas::SchemaWithRef) ? schema.ref_siblings : schema
      target = OpenAPIParser::SchemaValidator.json_value?(coerced) ? coerced : value

      if (sub_schema = owner.unevaluated_properties) && target.is_a?(Hash)
        # Usually every property is evaluated, so the Array is made only when one is not.
        names = nil
        target.each_key { |name| (names ||= []) << name unless record.property?(name) }
        return [nil, OpenAPIParser::NotExistPropertyDefinition.new(names, owner.object_reference)] if names && sub_schema.raw_schema == false

        names&.each do |name|
          v, err = validate_schema(target[name], sub_schema)
          return [nil, err] if err

          target[name] = v if @coerce_value
        end
        record.add_all_properties
      end

      if (sub_schema = owner.unevaluated_items) && target.is_a?(Array)
        target.each_index do |idx|
          next if record.item?(idx)

          v, err = validate_schema(target[idx], sub_schema)
          return [nil, err] if err

          target[idx] = v if @coerce_value
        end
        record.add_all_items
      end

      [coerced, nil]
    end

    # @return [Array<OpenAPIParser::SchemaValidator::Base>]
    def composition_validators(schema)
      validators = []
      validators << any_of_validator if schema.any_of
      validators << all_of_validator if schema.all_of
      validators << one_of_validator if schema.one_of
      validators << if_then_else_validator if schema.if_schema
      validators
    end

    # All the keywords in a schema apply to the value, so the composition
    # keywords and the keywords next to them are all checked.
    # `type` goes first, so that the other steps see the coerced value.
    # @return [Array] coerced value and error
    def validate_composition(value, schema, **keyword_args)
      composition_steps = composition_validators(schema).map do |v|
        ->(input) { v.coerce_and_validate(input, schema, **keyword_args) }
      end
      # Skip discriminator dispatch when checking sibling keywords.
      parents = (keyword_args[:parent_discriminator_schemas] || []) + [schema]
      other_step = ->(input) { validate_without_composition(input, schema, **keyword_args, parent_discriminator_schemas: parents) }

      validate_in_order(value, schema.type ? [other_step, *composition_steps] : [*composition_steps, other_step])
    end

    # @return [Array] coerced value and error
    def validate_without_composition(value, schema, **keyword_args)
      return coerce_into_type_array(value, schema, **keyword_args) if coerce_into_type_array?(value, schema)

      if (v = validator(value, schema))
        if keyword_args.empty?
          return v.coerce_and_validate(value, schema)
        else
          return v.coerce_and_validate(value, schema, **keyword_args)
        end
      end

      # unknown return error
      OpenAPIParser::ValidateError.build_error_result(value, schema)
    end

    # @return [OpenAPIParser::SchemaValidator::Base, nil]
    def validator(value, schema)
      return nil_validator if value.nil?

      # 3.1: `format: binary` with `string` in an array-form `type` accepts a
      # non-String object such as an uploaded file, the same way as a single
      # `type: string`. The string validator skips the check for `binary`.
      return string_validator if binary_string_in_type_array?(value, schema)

      # 3.1: pick the type from an Array whose primitive class matches the
      # value, then dispatch as if it were a single-type schema. If nothing
      # matches we still pick a candidate so the relevant validator emits
      # a sensible error rather than silently accepting via the unspecified
      # fallback.
      effective_type = schema.type
      if effective_type.is_a?(Array)
        matched = pick_type(value, effective_type, schema)
        return type_mismatch_validator if matched.nil?

        effective_type = matched
      end

      # JSON Schema applies each keyword when the value has the type the
      # keyword is for, whether or not `type` is set.
      effective_type ||= pick_type(value, VALUE_TYPES, schema)

      validator_for_type(effective_type)
    end

    # @return [OpenAPIParser::SchemaValidator::Base]
    def validator_for_type(type)
      case type
      when 'string'
        string_validator
      when 'integer'
        integer_validator
      when 'boolean'
        boolean_validator
      when 'number'
        float_validator
      when 'object'
        object_validator
      when 'array'
        array_validator
      when 'null'
        # 3.1: only nil values are valid here. nil is handled earlier in
        # this method, so a non-nil value reaching this branch is a type
        # mismatch that should fail validation.
        type_mismatch_validator
      else
        unspecified_type_validator
      end
    end

    # 3.1: a non-String value for an array-form `type` that lists `string`
    # with `format: binary`, such as an uploaded file object.
    def binary_string_in_type_array?(value, schema)
      return false if value.is_a?(String)

      schema.format == 'binary' && schema.type.is_a?(Array) && schema.type.include?('string')
    end

    # 3.1: when coercing, a value whose class matches no listed type is tried
    # against each listed type, the same way a single `type` coerces it.
    # Request params arrive as Strings ("5" for `type: [integer, "null"]`),
    # and a single `type: integer` also coerces a Float such as 1.0.
    # nil is left to the nil validator, as it is for a single `type`.
    # @return [Boolean]
    def coerce_into_type_array?(value, schema)
      return false unless @coerce_value && !value.nil?

      schema.type.is_a?(Array) && pick_type(value, schema.type, schema).nil?
    end

    # 3.1: returns the first listed type that coerces, or the first type's error.
    # @return [Array] coerced value and error
    def coerce_into_type_array(value, schema, **keyword_args)
      first_error = nil
      (schema.type - ['null']).each do |type|
        v = validator_for_type(type)
        coerced, err = if keyword_args.empty?
                         v.coerce_and_validate(value, schema)
                       else
                         v.coerce_and_validate(value, schema, **keyword_args)
                       end
        return [coerced, nil] if err.nil?

        first_error ||= err
      end
      return [nil, first_error] if first_error

      type_mismatch_validator.coerce_and_validate(value, schema)
    end

    def type_mismatch_validator
      @type_mismatch_validator ||= OpenAPIParser::SchemaValidator::TypeMismatchValidator.new(self, @coerce_value)
    end

    def pick_type(value, types, schema)
      types.find do |t|
        case t
        when 'string'  then value.is_a?(String)
        when 'integer' then integer_validator.integer?(value, schema)
        when 'number'  then value.is_a?(Numeric)
        when 'boolean' then value == true || value == false
        when 'array'   then value.is_a?(Array)
        when 'object'  then value.is_a?(Hash)
        when 'null'    then value.nil?
        end
      end
    end

    def string_validator
      @string_validator ||= OpenAPIParser::SchemaValidator::StringValidator.new(self, @allow_empty_date_and_datetime, @coerce_value, @datetime_coerce_class, @date_coerce_class)
    end

    def integer_validator
      @integer_validator ||= OpenAPIParser::SchemaValidator::IntegerValidator.new(self, @coerce_value)
    end

    def float_validator
      @float_validator ||= OpenAPIParser::SchemaValidator::FloatValidator.new(self, @coerce_value)
    end

    def boolean_validator
      @boolean_validator ||= OpenAPIParser::SchemaValidator::BooleanValidator.new(self, @coerce_value)
    end

    def object_validator
      @object_validator ||= OpenAPIParser::SchemaValidator::ObjectValidator.new(self, @coerce_value)
    end

    def array_validator
      @array_validator ||= OpenAPIParser::SchemaValidator::ArrayValidator.new(self, @coerce_value)
    end

    def any_of_validator
      @any_of_validator ||= OpenAPIParser::SchemaValidator::AnyOfValidator.new(self, @coerce_value)
    end

    def all_of_validator
      @all_of_validator ||= OpenAPIParser::SchemaValidator::AllOfValidator.new(self, @coerce_value)
    end

    def one_of_validator
      @one_of_validator ||= OpenAPIParser::SchemaValidator::OneOfValidator.new(self, @coerce_value)
    end

    def if_then_else_validator
      @if_then_else_validator ||= OpenAPIParser::SchemaValidator::IfThenElseValidator.new(self, @coerce_value)
    end

    def nil_validator
      @nil_validator ||= OpenAPIParser::SchemaValidator::NilValidator.new(self, @coerce_value)
    end

    def unspecified_type_validator
      @unspecified_type_validator ||= OpenAPIParser::SchemaValidator::UnspecifiedTypeValidator.new(self, @coerce_value)
    end
end
