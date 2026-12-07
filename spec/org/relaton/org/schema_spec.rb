require "json"
require "tmpdir"

# The attributes of each reference instance whose alignment the expansion of
# that instance carries: the class, and the key a record states the attribute
# as. Together they cover W3C ORG, PROV-O, SKOS and OWL-Time.
ALIGNED = {
  "cie-jtc-08" => [
    [Relaton::Org::Unit, "identifiers"],
    [Relaton::Org::Unit, "parents"],
    [Relaton::Org::Unit::Kind, "scheme"],
    [Relaton::Org::Unit::Kind, "shared"],
    [Relaton::Org::Unit::Identifier, "notation"],
  ],
  "bipm-cctf" => [
    [Relaton::Org::Unit, "identifiers"],
    [Relaton::Org::Unit, "parents"],
    [Relaton::Org::Unit::Kind, "scheme"],
    [Relaton::Org::Unit::Validity, "from"],
    [Relaton::Org::Unit::Validity, "to"],
    [Relaton::Org::Unit::Post, "holder"],
    [Relaton::Org::Unit::Post, "role"],
    [Relaton::Org::Unit::Event, "decidedBy"],
  ],
  "itu-sg-21" => [
    [Relaton::Org::Unit, "parents"],
    [Relaton::Org::Unit::Kind, "shared"],
    [Relaton::Org::Unit::Event, "decidedBy"],
  ],
}.freeze

# The expansion of a document by the generated context: every term is a compact
# IRI in the context's prefixes, or a nested context scoped to the attribute
# that holds a nested record, which is all this context states.
def expand_term(term, context)
  return term if term.start_with?("@")

  prefix, _, local = term.partition(":")
  context.key?(prefix) ? "#{context[prefix]}#{local}" : term
end

def expand_context(document, context)
  case document
  when Array
    document.map { |item| expand_context(item, context) }
  when Hash
    document.to_h { |key, value| expand_pair(key, value, context) }
  else
    document
  end
end

# One key and its value: the term the context gives the key, and the value read
# through the context the term scopes to it
def expand_pair(key, value, context)
  term = context[key]
  nested = term.is_a?(Hash) ? context.merge(term.fetch("@context")) : context
  iri = expand_term(term.is_a?(Hash) ? term["@id"] : term || key, context)
  [iri, expand_context(value, nested)]
end

# Every IRI an expanded document states a property as
def expanded_properties(node)
  case node
  when Array
    node.flat_map { |item| expanded_properties(item) }
  when Hash
    node.keys.select { |key| key.start_with?("http") } +
      node.values.flat_map { |value| expanded_properties(value) }
  else
    []
  end
end

# The keys of a document that the definition it is read through does not
# declare, at every depth
def undeclared_keys(node, definition, schema)
  return array_undeclared(node, definition, schema) if node.is_a?(Array)
  return [] unless node.is_a?(Hash)

  properties = definition.fetch("properties")
  unknown_keys(node, properties) + nested_undeclared(node, properties, schema)
end

def array_undeclared(node, definition, schema)
  node.flat_map { |item| undeclared_keys(item, definition, schema) }
end

def unknown_keys(node, properties)
  node.keys.reject { |key| properties.key?(key) }
end

def nested_undeclared(node, properties, schema)
  node.flat_map do |key, value|
    property = properties[key] || {}
    reference = property["items"] || property
    next [] unless reference["$ref"]

    undeclared_keys(value, definition_of(reference, schema), schema)
  end
end

# @return [Hash] the definition a reference points at
def definition_of(reference, schema)
  schema.dig(*reference["$ref"].delete_prefix("#/").split("/"))
end

# @return [String] the block the shapes state one attribute's property shape in
def property_shape(shacl, table, row)
  name = table.class_row(row.klass).local_name
  shacl[/^shape:#{name}_#{row.name}\n.*?\.\n/m]
end

def instance_json(name)
  JSON.parse(Relaton::Org::Unit.from_xml(
    File.read("fixtures/#{name}.xml", encoding: "UTF-8"),
  ).to_json)
end

describe Relaton::Org::Schema do
  it "generates the four artifacts" do
    expect(described_class.generate.keys)
      .to contain_exactly("unit.shacl.ttl", "unit.schema.json", "unit.owl.ttl",
                          "unit.context.jsonld")
  end

  it "generates the same bytes twice" do
    expect(described_class.generate).to eq(described_class.generate)
  end

  it "holds the committed artifacts current" do
    expect(described_class.stale).to be_empty
  end

  it "reports a directory that holds a stale artifact" do
    Dir.mktmpdir do |dir|
      described_class.write(dir)
      path = File.join(dir, "unit.schema.json")
      File.write(path, "{}\n", encoding: "UTF-8")
      expect(described_class.stale(dir)).to eq(["unit.schema.json"])
    end
  end
end

describe Relaton::Org::Schema::Table do
  let(:table) { described_class.new }

  it "holds every class the record composes, once, from the record itself" do
    expect(table.classes.map(&:klass)).to start_with(Relaton::Org::Unit)
    expect(table.classes.map(&:klass)).to eq(table.classes.map(&:klass).uniq)
    expect(table.classes.size).to eq(21)
  end

  it "aligns a secretariat and a contact with nothing, and says so" do
    rows = [table.row_for(Relaton::Org::Unit, "secretariats"),
            table.row_for(Relaton::Org::Unit, "contacts")]
    expect(rows.map(&:aligned)).to all(be_empty)
    expect(rows.map(&:mapping)).to all(eq(:none))
    expect(rows.map(&:note)).to all(include("W3C ORG holds no property"))
  end

  it "holds a row for every attribute of every class" do
    expect(table.rows.size).to eq(table.classes.sum { |row|
      row.klass.attributes.size
    })
  end

  it "expands a term through the prefixes of the table" do
    expect(table.expand("org:OrganizationalUnit"))
      .to eq("http://www.w3.org/ns/org#OrganizationalUnit")
    expect(table.expand("<https://relaton.org/ns/units>"))
      .to eq("https://relaton.org/ns/units")
  end

  it "refuses a table that gives a class an attribute it does not declare" do
    data = described_class.load
    data.fetch("classes").fetch("Relaton::Org::Unit::Kind")
      .fetch("attributes")["nope"] = { "as" => "rel:nope" }
    expect { described_class.new(data: data) }
      .to raise_error(Relaton::Org::Error,
                      /attributes it does not declare: nope/)
  end

  # A note written in flow style is cut at its first comma, and the rest of it
  # becomes a key of its row that no reader knows, so the artifacts state a
  # shorter note than the table wrote
  it "holds no key a row may not state, so no note is cut at a comma" do
    allowed = %w[as aligned mapping range context required scheme values note]
    classes = described_class.load.fetch("classes").values
    rows = classes.flat_map { |klass| klass.fetch("attributes").values }
    expect(rows.flat_map(&:keys).uniq - allowed).to be_empty
  end
end

describe "the generated SHACL shapes" do
  let(:shacl) { Relaton::Org::Schema.generate.fetch("unit.shacl.ttl") }
  let(:table) { Relaton::Org::Schema::Table.new }

  it "state a property shape per attribute, on the term the table gives" do
    table.rows.each do |row|
      expect(shacl).to include("sh:path #{row.term}")
    end
  end

  it "constrain a nested record by the shape of its class" do
    expect(shacl).to include("sh:node shape:StatusAssignment")
    expect(shacl).to include(%(sh:targetClass rel:Unit))
  end

  it "state the shared values of every attribute a scheme holds" do
    rows = table.rows.select(&:scheme)
    expect(rows.map(&:scheme).uniq)
      .to contain_exactly(:event_types, :functions, :kinds, :liaison_types,
                          :member_roles, :status)
    expect(rows.select { |row| row.scheme == :member_roles }.map(&:name))
      .to eq(%w[role role])
    rows.each do |row|
      shape = property_shape(shacl, table, row)
      Relaton::Org::Schemes.shared(row.scheme).each do |value|
        expect(shape).to include(%("#{value}"))
      end
    end
  end

  it "state a date as a choice of the precisions a body states it at" do
    shape = shacl[/^shape:Validity_from\n.*?\.\n/m]
    expect(shape).to include("sh:or ( ")
    expect(shacl).to include("sh:datatype xsd:gYear")
    expect(shacl).to include("sh:datatype xsd:dateTime")
  end

  it "require what the table requires, and nothing more" do
    expect(shacl.scan("sh:minCount 1").size)
      .to eq(table.rows.count(&:required?))
    expect(shacl).to include("sh:minCount 1 ;")
  end
end

describe "the generated JSON Schema" do
  let(:schema) { JSON.parse(Relaton::Org::Schema.generate.fetch("unit.schema.json")) }
  let(:table) { Relaton::Org::Schema::Table.new }

  it "declares a definition per class, with exactly its attributes" do
    expect(schema.fetch("$defs").keys).to eq(table.classes.map(&:local_name))
    table.classes.each do |row|
      definition = schema.fetch("$defs").fetch(row.local_name)
      expect(definition.fetch("properties").keys)
        .to match_array(row.attributes.map(&:name))
      expect(definition.fetch("required"))
        .to eq(row.attributes.select(&:required?).map(&:name))
      expect(definition.fetch("additionalProperties")).to be(false)
    end
  end

  it "declares no key a reference instance does not state, at any depth" do
    %w[cie-jtc-08 bipm-cctf itu-sg-21].each do |name|
      expect(undeclared_keys(instance_json(name), schema.dig("$defs", "Unit"),
                             schema))
        .to be_empty
    end
  end

  it "enumerates the shared values of a scheme and the values of a model" do
    status = schema.dig("$defs", "StatusAssignment", "properties", "status")
    expect(status.fetch("enum")).to eq(Relaton::Org::Schemes.shared(:status))
    certainty = schema.dig("$defs", "LifecycleEvent", "properties", "certainty")
    expect(certainty.fetch("enum")).to eq(%w[stated inferred])
  end

  it "states a date as a string with the model's pattern" do
    from = schema.dig("$defs", "Validity", "properties", "from")
    expect(from).to include("type" => "string")
    expect(from.fetch("pattern")).to start_with("^")
    expect(from.fetch("pattern")).to end_with("$")
  end
end

describe "the generated ontology" do
  let(:owl) { Relaton::Org::Schema.generate.fetch("unit.owl.ttl") }
  let(:table) { Relaton::Org::Schema::Table.new }

  it "states every class, with the vocabulary classes it is a kind of" do
    table.classes.each { |row| expect(owl).to include("#{row.term}\n") }
    expect(owl).to include("rdfs:subClassOf org:OrganizationalUnit")
    expect(owl).to include("rdfs:subClassOf org:ChangeEvent")
    expect(owl).to include("rdfs:subClassOf time:Interval")
    expect(owl).to include("rdfs:subClassOf skos:Concept")
    expect(owl).to include("rdfs:subClassOf prov:Association")
    expect(owl).to include("rdfs:subClassOf org:Post")
  end

  it "declares every term once, with the classes that state it" do
    table.rows.map(&:term).uniq.each do |term|
      expect(owl.scan(/^#{Regexp.escape(term)}\n/).size).to eq(1)
    end
    expect(owl).to include("rdfs:domain rel:Validity")
  end

  it "states the classes that share a term as a union" do
    expect(owl).to include("owl:unionOf ( rel:Identifier rel:UnitReference )")
  end

  it "aligns a term with a vocabulary property, at the strength given" do
    expect(owl).to include("rdfs:seeAlso org:subOrganizationOf")
    expect(owl).to include("rdfs:subPropertyOf org:member")
    expect(owl).to include("rdfs:subPropertyOf org:heldBy")
    expect(owl).to include("rdfs:seeAlso time:hasBeginning")
    expect(owl).to include("rdfs:seeAlso prov:hadRole")
  end

  it "forces no vocabulary term onto a secretariat or a contact" do
    %w[rel:secretariat rel:contact].each do |term|
      block = owl[/^#{Regexp.escape(term)}\n.*?\.\n/m]
      expect(block).to include("rdfs:domain rel:Unit")
      expect(block).not_to include("rdfs:seeAlso")
      expect(block).not_to include("rdfs:subPropertyOf")
      expect(block).not_to include("owl:equivalentProperty")
    end
  end
end

describe "the generated JSON-LD context" do
  let(:context) do
    JSON.parse(Relaton::Org::Schema.generate.fetch("unit.context.jsonld"))
      .fetch("@context")
  end
  let(:table) { Relaton::Org::Schema::Table.new }

  it "states the prefixes, the classes and the node of the record" do
    expect(context).to include("org" => "http://www.w3.org/ns/org#")
    expect(context).to include("Unit" => "rel:Unit")
    expect(context).to include("id" => "@id")
  end

  ALIGNED.each do |name, rows|
    it "expands #{name} onto the vocabulary term of the attributes it states" do
      properties = expanded_properties(expand_context(instance_json(name),
                                                      context))
      rows.each do |klass, attribute|
        table.row_for(klass, attribute).aligned.each do |term|
          expect(properties).to include(table.expand(term))
        end
      end
    end
  end

  it "carries ORG, PROV-O, SKOS and OWL-Time between them" do
    aligned = ALIGNED.values.flatten(1).flat_map do |klass, key|
      table.row_for(klass, key).aligned
    end
    namespaces = aligned.map do |term|
      table.expand(term)[%r{\A(https?://[^#]+)#}, 1]
    end.uniq
    expect(namespaces).to contain_exactly(
      "http://www.w3.org/ns/org", "http://www.w3.org/ns/prov",
      "http://www.w3.org/2004/02/skos/core", "http://www.w3.org/2006/time"
    )
  end

  it "expands the six parents of the CIE record onto six statements" do
    expanded = expand_context(instance_json("cie-jtc-08"), context)
    parents = expanded.fetch("http://www.w3.org/ns/org#subOrganizationOf")
    expect(parents.size).to eq(6)
    expect(parents.map do |parent|
      parent.fetch("https://relaton.org/ns/units#unit")
            .fetch("https://relaton.org/ns/units#ref")
    end)
      .to eq(%w[https://relaton.org/units/cie/division/1
                https://relaton.org/units/cie/division/2
                https://relaton.org/units/cie/division/3
                https://relaton.org/units/cie/division/4
                https://relaton.org/units/cie/division/6
                https://relaton.org/units/cie/division/8])
  end
end
