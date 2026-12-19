# frozen_string_literal: true

require "spec_helper"
require "timeout"
require "tmpdir"

describe PusherFake::Server::SocketServer, "#run" do
  let(:options) { { host: "127.0.0.1", port: port } }
  let(:port)    { PusherFake::Configuration.new.socket_options[:port] }
  let(:queue)   { Queue.new }

  let(:client) do
    Timeout.timeout(5) do
      TCPSocket.new("127.0.0.1", port)
    rescue Errno::ECONNREFUSED
      sleep 0.01

      retry
    end
  end

  let(:server) do
    described_class.new(options) { |socket| queue << socket }
  end

  around do |example|
    thread = Thread.new { server.run }

    Thread.pass until thread.stop?

    example.run
  ensure
    server.stop
    thread.join(5)
  end

  it "yields each accepted connection as a socket" do
    client

    expect(Timeout.timeout(5) { queue.pop }).to be_a(PusherFake::Server::Socket)
  end

  context "when the block raises" do
    let(:server) { described_class.new(options) { raise "boom" } }

    it "closes the client" do
      allow(PusherFake).to receive(:log)

      expect(Timeout.timeout(5) { client.read }).to eq("")
    end

    it "logs the failure" do
      allow(PusherFake).to receive(:log)

      Timeout.timeout(5) { client.read }

      expect(PusherFake).to have_received(:log).with("SOCKET FAILED: RuntimeError: boom")
    end
  end

  context "with TLS and missing TLS options" do
    let(:options) do
      { host: "127.0.0.1", port: port, secure: true, tls_options: { cert_chain_file: "/path/to/cert" } }
    end

    it "closes the client and logs the failure" do
      allow(PusherFake).to receive(:log)

      expect(Timeout.timeout(5) { client.read }).to eq("")
      expect(PusherFake).to have_received(:log).with(/\ASOCKET FAILED: ArgumentError: /)
    end
  end

  context "with TLS" do
    let(:directory) { Dir.mktmpdir }
    let(:key)       { OpenSSL::PKey::RSA.new(2048) }

    let(:certificate) do
      OpenSSL::X509::Certificate.new.tap do |certificate|
        certificate.version    = 2
        certificate.serial     = 1
        certificate.subject    = certificate.issuer = OpenSSL::X509::Name.parse("/CN=localhost")
        certificate.public_key = key.public_key
        certificate.not_before = Time.now - 60
        certificate.not_after  = Time.now + 3600
        certificate.sign(key, OpenSSL::Digest.new("SHA256"))
      end
    end

    let(:options) do
      { host: "127.0.0.1", port: port, secure: true, tls_options: tls_options }
    end

    let(:tls_options) do
      {
        private_key_file: File.join(directory, "key.pem"),
        cert_chain_file:  File.join(directory, "cert.pem")
      }.tap do |files|
        File.write(files[:private_key_file], key.to_pem)
        File.write(files[:cert_chain_file], certificate.to_pem)
      end
    end

    after do
      FileUtils.remove_entry(directory)
    end

    it "yields connections made over TLS" do
      OpenSSL::SSL::SSLSocket.new(client, OpenSSL::SSL::SSLContext.new).connect

      expect(Timeout.timeout(5) { queue.pop }).to be_a(PusherFake::Server::Socket)
    end

    it "closes clients still handshaking when stopped" do
      client

      sleep 0.1
      server.stop

      expect(Timeout.timeout(5) { client.read }).to eq("")
    end

    it "drops plain clients" do
      client.write("garbage\r\n\r\n")

      expect { Timeout.timeout(5) { client.read } }.to raise_error(Errno::ECONNRESET)
      expect(queue).to be_empty
    end
  end
end

describe PusherFake::Server::SocketServer, "#stop" do
  let(:options) { { host: "127.0.0.1", port: port } }
  let(:port)    { PusherFake::Configuration.new.socket_options[:port] }
  let(:queue)   { Queue.new }

  let(:client) do
    Timeout.timeout(5) do
      TCPSocket.new("127.0.0.1", port)
    rescue Errno::ECONNREFUSED
      sleep 0.01

      retry
    end
  end

  let(:server) do
    described_class.new(options) { |socket| queue << socket }
  end

  around do |example|
    thread = Thread.new { server.run }

    Thread.pass until thread.stop?

    example.run
  ensure
    server.stop
    thread.join(5)
  end

  it "closes open connections" do
    client
    Timeout.timeout(5) { queue.pop }

    server.stop

    expect(Timeout.timeout(5) { client.read }).to eq("")
  end

  it "stops listening" do
    client
    Timeout.timeout(5) { queue.pop }

    server.stop

    expect { TCPSocket.new("127.0.0.1", port) }.to raise_error(Errno::ECONNREFUSED)
  end

  it "does not raise when the server never ran" do
    server = described_class.new(options)

    expect { server.stop }.not_to raise_error
  end

  it "closes connections tracked after stopping" do
    connection = instance_double(TCPSocket, close: nil)
    stopped    = described_class.new(options)

    stopped.stop
    stopped.send(:track, connection)

    expect(connection).to have_received(:close)
  end
end
