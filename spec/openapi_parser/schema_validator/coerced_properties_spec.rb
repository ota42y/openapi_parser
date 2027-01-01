require_relative '../../spec_helper'

# Several schemas can check the same property of an object. With coerce_value,
# the first one puts the date in the object. Keywords check JSON values, so the
# others have to see the original string.
RSpec.describe 'dates that are checked again after coercion' do
  let(:date_time_options) { ::OpenAPIParser::SchemaValidator::Options.new(coerce_value: true, datetime_coerce_class: DateTime) }
  let(:integer) { { 'type' => 'integer' } }
  let(:date_time) { { 'type' => 'string', 'format' => 'date-time' } }
  let(:time) { '2026-11-05T00:00:00Z' }

  def object(property_schema)
    { 'type' => 'object', 'properties' => { 'a' => property_schema } }
  end

  def array(keywords)
    { 'type' => 'array' }.merge(keywords)
  end

  def validate(schema, value, validate_options)
    raw = {
      'openapi' => '3.1.0',
      'info' => { 'title' => 'test', 'version' => '1.0' },
      'paths' => {},
      'components' => { 'schemas' => { 'DateTime' => object(date_time), 'Target' => schema } },
    }
    root = OpenAPIParser.parse(raw, strict_reference_validation: true)
    OpenAPIParser::SchemaValidator.validate(value, root.components.schemas['Target'], validate_options)
  end

  context 'with coerce_value and datetime_coerce_class' do
    let(:short) { { 'type' => 'string', 'maxLength' => 20 } }

    it 'checks the original string with every keyword and returns the DateTime'

    it 'compares const and enum for the whole object with the original string'

    it 'checks the original strings in arrays'

    it 'checks two strings for the same time separately'

    it 'finds the one oneOf member that accepts the value without coercion'

    it 'picks the schema of a discriminator with the original string'

    it 'works with Time and Date'
  end
end
