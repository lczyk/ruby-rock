#!/usr/bin/env ruby

require 'rexml/document'

xml_data = <<-XML
<root message="Hello, REXML!">
  <item>First</item>
  <item>Second</item>
  <item>Third</item>
</root>
XML

begin
  doc = REXML::Document.new(xml_data)
  items = []
  doc.elements.each('root/item') do |element|
    items << element.text
  end
  # assert that we have exactly 3 items
  raise "REXML test failed" unless items.size == 3
  raise "REXML test failed" unless items == ['First', 'Second', 'Third']
  puts "Parsed items: #{items.join(', ')}"

  root_message = doc.root.attributes['message']
  raise "REXML test failed" unless root_message == "Hello, REXML!"
  puts "Root message attribute: #{root_message}"

  # Also check the version of REXML
  rexml_version = REXML::VERSION
  # We must be at least version 3.4.2 due to  CVE-2025-58767
  required_version = Gem::Version.new('3.4.2')
  current_version = Gem::Version.new(rexml_version)
  raise "REXML version test failed" unless current_version >= required_version
  puts "REXML version: #{rexml_version} (meets requirement of >= #{required_version})"
rescue => e
  puts "Error during test: #{e.class}: #{e.message}"
  exit 1
end

# Also test that rss/rexmlparser 
# works correctly since it depends on REXML

require 'rss'

begin
  rss_data = <<-RSS
<rss version="2.0">
  <channel>
    <title>Sample RSS Feed</title>
    <link>http://www.example.com/</link>
    <description>This is a sample RSS feed</description>
    <item>
      <title>First Item</title>
      <link>http://www.example.com/first</link>
      <description>This is the first item</description>
    </item>
    <item>
      <title>Second Item</title>
      <link>http://www.example.com/second</link>
      <description>This is the second item</description>
    </item>
  </channel>
</rss>
  RSS

  rss = RSS::Parser.parse(rss_data, false)
  raise "RSS parsing failed" unless rss.items.size == 2
  puts "Parsed RSS items: #{rss.items.map(&:title).join(', ')}"
rescue => e
  puts "Error during RSS test: #{e.class}: #{e.message}"
  exit 1
end

puts "All REXML tests passed."
exit 0

