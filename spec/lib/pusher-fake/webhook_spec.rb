# frozen_string_literal: true

require "spec_helper"

describe PusherFake::Webhook, ".trigger" do
  subject { described_class }

  let(:data)      { { channel: "name" } }
  let(:name)      { "channel_occupied" }
  let(:digest)    { instance_double(OpenSSL::Digest::SHA256) }
  let(:webhooks)  { ["http://example.com/hook"] }
  let(:signature) { "signature" }

  let(:configuration) do
    instance_double(PusherFake::Configuration,
                    key:      "key",
                    secret:   "secret",
                    webhooks: webhooks)
  end

  let(:headers) do
    {
      "Content-Type"       => "application/json",
      "X-Pusher-Key"       => configuration.key,
      "X-Pusher-Signature" => signature
    }
  end

  let(:payload) do
    JSON.generate(events: [data.merge(name: name)], time_ms: Time.now.to_i)
  end

  before do
    allow(OpenSSL::HMAC).to receive(:hexdigest).and_return(signature)
    allow(OpenSSL::Digest).to receive(:new).with("SHA256").and_return(digest)
    allow(Net::HTTP).to receive(:post)
    allow(Thread).to receive(:new).and_yield
    allow(PusherFake).to receive(:log)
    allow(PusherFake).to receive(:configuration).and_return(configuration)
  end

  it "generates a signature" do
    subject.trigger(name, data)

    expect(OpenSSL::HMAC).to have_received(:hexdigest)
      .with(digest, configuration.secret, payload)
  end

  it "posts the payload to the webhook URL" do
    subject.trigger(name, data)

    expect(Net::HTTP).to have_received(:post)
      .with(URI(webhooks.first), payload, headers)
  end

  it "logs and ignores a failed post" do
    allow(Net::HTTP).to receive(:post).and_raise(Errno::ECONNREFUSED)

    expect { subject.trigger(name, data) }.not_to raise_error
    expect(PusherFake).to have_received(:log).with(/\AHOOK FAILED: /)
  end

  it "logs sending the hook" do
    subject.trigger(name, data)

    expect(PusherFake).to have_received(:log).with("HOOK: #{payload}")
  end
end
