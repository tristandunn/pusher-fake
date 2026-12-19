# frozen_string_literal: true

require "spec_helper"
require "timeout"

describe PusherFake::Server::Socket do
  subject { described_class.new(io) }

  let(:driver)   { instance_double(WebSocket::Driver::Server, start: nil, text: nil, parse: nil) }
  let(:handlers) { {} }
  let(:io)       { instance_double(IO, write: nil, close: nil, closed?: false, readpartial: nil) }

  before do
    allow(driver).to receive(:on) { |name, &block| handlers[name] = block }
    allow(WebSocket::Driver).to receive(:server).and_return(driver)

    subject
  end

  it "starts the driver when connected" do
    handlers[:connect].call

    expect(driver).to have_received(:start).with(no_args)
  end

  it "ignores messages when no callback is set" do
    expect { handlers[:message].call(double(data: "data")) }.not_to raise_error
  end
end

describe PusherFake::Server::Socket, "#onopen" do
  subject { described_class.new(io) }

  let(:handlers) { {} }
  let(:io)       { instance_double(IO, write: nil, close: nil, closed?: false, readpartial: nil) }

  let(:driver) do
    instance_double(WebSocket::Driver::Server, start: nil, text: nil, parse: nil)
  end

  before do
    allow(driver).to receive(:on) { |name, &block| handlers[name] = block }
    allow(WebSocket::Driver).to receive(:server).and_return(driver)

    subject
  end

  it "calls the block when the driver opens" do
    block = double(call: nil)

    subject.onopen { block.call }
    handlers[:open].call(double)

    expect(block).to have_received(:call).with(no_args)
  end
end

describe PusherFake::Server::Socket, "#onmessage" do
  subject { described_class.new(io) }

  let(:handlers) { {} }
  let(:io)       { instance_double(IO, write: nil, close: nil, closed?: false, readpartial: nil) }

  let(:driver) do
    instance_double(WebSocket::Driver::Server, start: nil, text: nil, parse: nil)
  end

  before do
    allow(driver).to receive(:on) { |name, &block| handlers[name] = block }
    allow(WebSocket::Driver).to receive(:server).and_return(driver)

    subject
  end

  it "passes the message data to the block" do
    block = double(call: nil)

    subject.onmessage { |data| block.call(data) }
    handlers[:message].call(double(data: "data"))

    expect(block).to have_received(:call).with("data")
  end
end

describe PusherFake::Server::Socket, "#onclose" do
  subject { described_class.new(io) }

  let(:handlers) { {} }
  let(:io)       { instance_double(IO, write: nil, close: nil, closed?: false, readpartial: nil) }

  let(:driver) do
    instance_double(WebSocket::Driver::Server, start: nil, text: nil, parse: nil)
  end

  before do
    allow(driver).to receive(:on) { |name, &block| handlers[name] = block }
    allow(WebSocket::Driver).to receive(:server).and_return(driver)

    subject
  end

  it "calls the block when the driver closes" do
    block = double(call: nil)

    subject.onclose { block.call }
    handlers[:close].call

    expect(block).to have_received(:call).with(no_args)
  end
end

describe PusherFake::Server::Socket, "#send" do
  subject { described_class.new(io) }

  let(:driver) { instance_double(WebSocket::Driver::Server, on: nil, start: nil, text: nil, parse: nil) }
  let(:io)     { instance_double(IO, write: nil, close: nil, closed?: false, readpartial: nil) }

  before do
    allow(WebSocket::Driver).to receive(:server).and_return(driver)

    subject
  end

  it "sends the data as text through the driver" do
    subject.send(:data)

    expect(driver).to have_received(:text).with(:data)
  end
end

describe PusherFake::Server::Socket, "#write" do
  subject { described_class.new(io) }

  let(:driver) { instance_double(WebSocket::Driver::Server, on: nil, start: nil, text: nil, parse: nil) }
  let(:io)     { instance_double(IO, write: nil, close: nil, closed?: false, readpartial: nil) }

  before do
    allow(WebSocket::Driver).to receive(:server).and_return(driver)

    subject
  end

  it "writes the data to the IO" do
    subject.write("data")

    expect(io).to have_received(:write).with("data")
  end

  it "closes the IO when the write fails" do
    allow(io).to receive(:write).and_raise(IOError)

    subject.write("data")

    expect(io).to have_received(:close)
  end
end

describe PusherFake::Server::Socket, "#run" do
  subject { described_class.new(io) }

  let(:driver) { instance_double(WebSocket::Driver::Server, on: nil, start: nil, text: nil, parse: nil) }
  let(:io)     { instance_double(IO, write: nil, close: nil, closed?: false, readpartial: nil) }

  before do
    allow(WebSocket::Driver).to receive(:server).and_return(driver)

    subject
  end

  it "parses data until the IO is exhausted" do
    allow(io).to receive(:readpartial).and_return("one", "two", nil)

    subject.run

    expect(driver).to have_received(:parse).with("one")
    expect(driver).to have_received(:parse).with("two")
  end

  it "closes the IO after reading to the end" do
    subject.run

    expect(io).to have_received(:close)
  end

  it "closes the IO on an end of file error" do
    allow(io).to receive(:readpartial).and_raise(EOFError)

    expect { subject.run }.not_to raise_error
    expect(io).to have_received(:close)
  end
end

describe PusherFake::Server::Socket, "#close" do
  subject { described_class.new(io) }

  let(:driver) { instance_double(WebSocket::Driver::Server, on: nil, start: nil, text: nil, parse: nil) }
  let(:io)     { instance_double(IO, write: nil, close: nil, closed?: false, readpartial: nil) }

  before do
    allow(WebSocket::Driver).to receive(:server).and_return(driver)

    subject
  end

  it "closes the IO" do
    subject.close

    expect(io).to have_received(:close)
  end

  it "does not close an IO that is already closed" do
    allow(io).to receive(:closed?).and_return(true)

    subject.close

    expect(io).not_to have_received(:close)
  end

  it "calls the close callback once" do
    block = double(call: nil)

    subject.onclose { block.call }
    subject.close
    subject.close

    expect(block).to have_received(:call).once
  end

  it "closes while a write is blocked" do
    gate = Queue.new

    allow(io).to receive(:write) { gate.pop }

    writer = Thread.new { subject.write("data") }
    Thread.pass until writer.stop?

    Timeout.timeout(5) { subject.close }

    expect(io).to have_received(:close)

    gate << true
    writer.join
  end
end
