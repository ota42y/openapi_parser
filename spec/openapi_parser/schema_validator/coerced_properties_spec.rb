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

    it 'checks the original string with every keyword and returns the DateTime' do
      [
        { 'allOf' => [object(date_time), object(short)] },
        { 'allOf' => [object(date_time), object({ 'maxLength' => 20 })] },
        { '$ref' => '#/components/schemas/DateTime', 'properties' => { 'a' => short } },
        object(date_time).merge('patternProperties' => { '^a' => short }),
        object(date_time).merge('dependentSchemas' => { 'a' => object(short) }),
        { 'allOf' => [object(date_time), { 'oneOf' => [object(short), object(integer)] }] },
        { 'allOf' => [object(date_time), { 'unevaluatedProperties' => short }] },
      ].each do |schema|
        expect(validate(schema, { 'a' => time }, date_time_options)['a']).to be_a(DateTime)
        expect { validate(schema, { 'a' => '2026-11-05T00:00:00+09:00' }, date_time_options) }.to raise_error(OpenAPIParser::OpenAPIError)
      end
    end

    it 'compares const and enum for the whole object with the original string' do
      [
        { 'allOf' => [object(date_time), { 'const' => { 'a' => time } }] },
        object(date_time).merge('enum' => [{ 'a' => time }]),
      ].each do |schema|
        expect(validate(schema, { 'a' => time }, date_time_options)['a']).to be_a(DateTime)
        expect { validate(schema, { 'a' => '2026-11-05T00:00:00+09:00' }, date_time_options) }.to raise_error(OpenAPIParser::OpenAPIError)
      end
    end

    it 'checks the original strings in arrays' do
      later_time = '2026-11-05T09:00:00+09:00'
      {
        array('uniqueItems' => true) => [time, later_time],
        array('contains' => short) => [later_time, time],
        array('enum' => [[time]]) => [time],
        { 'not' => { 'const' => [later_time] } } => [time],
      }.each do |later, value|
        expect(validate({ 'allOf' => [array('items' => date_time), later] }, value, date_time_options)).to all(be_a(DateTime))
      end
      expect { validate({ 'allOf' => [array('items' => date_time), array('uniqueItems' => true)] }, [time, time], date_time_options) }.to raise_error(OpenAPIParser::NotUniqueItems)
      expect { validate({ 'allOf' => [array('items' => date_time), { 'not' => { 'const' => [time] } }] }, [time], date_time_options) }.to raise_error(OpenAPIParser::NotSchemaMatched)
    end

    it 'checks two strings for the same time separately' do
      first = { 'type' => 'object', 'properties' => { 'a' => date_time, 'b' => date_time } }
      second = { 'type' => 'object', 'properties' => { 'a' => short, 'b' => { 'type' => 'string', 'minLength' => 25 } } }
      value = validate({ 'allOf' => [first, second] }, { 'a' => time, 'b' => '2026-11-05T09:00:00+09:00' }, date_time_options)
      expect(value.values).to all(be_a(DateTime))
    end

    it 'finds the one oneOf member that accepts the value without coercion' do
      first = { 'type' => 'object', 'properties' => { 'n' => { 'oneOf' => [{ 'type' => 'string' }] }, 'a' => date_time } }
      one_of = %w[integer string].map { |type| { 'properties' => { 'a' => short, 'n' => { 'type' => type } } } }
      value = validate({ 'allOf' => [first, { 'oneOf' => one_of }] }, { 'n' => '1', 'a' => time }, date_time_options)
      expect(value['n']).to eq '1'
      expect(value['a']).to be_a(DateTime)
    end

    it 'picks the schema of a discriminator with the original string' do
      raw = {
        'openapi' => '3.0.3', 'info' => {}, 'paths' => {},
        'components' => { 'schemas' => {
          'Event' => object(date_time),
          'Target' => { 'allOf' => [object(date_time), { 'oneOf' => [{ '$ref' => '#/components/schemas/Event' }], 'discriminator' => { 'propertyName' => 'a', 'mapping' => { time => '#/components/schemas/Event' } } }] },
        } },
      }
      schema = OpenAPIParser.parse(raw, strict_reference_validation: true).components.schemas['Target']
      expect(OpenAPIParser::SchemaValidator.validate({ 'a' => time }, schema, date_time_options)['a']).to be_a(DateTime)
    end

    it 'works with Time and Date' do
      time_options = ::OpenAPIParser::SchemaValidator::Options.new(coerce_value: true, datetime_coerce_class: Time, date_coerce_class: Date)
      date = { 'type' => 'string', 'format' => 'date' }
      expect(validate({ 'allOf' => [object(date_time), object(short)] }, { 'a' => time }, time_options)['a']).to be_a(Time)
      expect(validate({ 'allOf' => [object(date), object(short)] }, { 'a' => '2026-11-05' }, time_options)['a']).to be_a(Date)
    end
  end
end
