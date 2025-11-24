# frozen_string_literal: true

module PusherFake
  # Socket and web server manager.
  module Server
    autoload :Application, "pusher-fake/server/application"
    autoload :ChainTrapHandlers, "pusher-fake/server/chain_trap_handlers"

    SSL_OPTIONS_ERROR = "The :ssl_options web option must include " \
                        ":private_key_file and :cert_chain_file when :ssl " \
                        "is enabled."
    SSL_SUPPORT_ERROR = "Puma was not built with SSL support."

    class << self
      # Start the servers.
      #
      # @see start_socket_server
      # @see start_web_server
      def start
        chain_trap_handlers

        web_server = nil

        EventMachine.run do
          web_server = start_web_server

          start_socket_server
        end
      ensure
        web_server&.stop(true)
      end

      # Start the WebSocket server.
      def start_socket_server
        EventMachine::WebSocket.start(configuration.socket_options) do |socket|
          socket.onopen do
            connection = Connection.new(socket)
            connection.establish

            socket.onmessage { |data| connection.process(data) }
            socket.onclose   { Channel.remove(connection) }
          end
        end
      end

      # Start the web server.
      #
      # @return [Puma::Server] The running web server.
      def start_web_server
        options = configuration.web_options
        server  = Puma::Server.new(Application, nil, log_writer: Puma::LogWriter.null)

        add_server_listener(server, options)

        server.tap(&:run)
      end

      private

      # Add a listener to the server, using SSL if configured.
      #
      # @param [Puma::Server] server The web server.
      # @param [Hash] options The web server options.
      def add_server_listener(server, options)
        host = options[:host]
        port = options[:port]

        if options[:ssl]
          server.add_ssl_listener(host, port, ssl_context_for(options[:ssl_options]))
        else
          server.add_tcp_listener(host, port)
        end
      end

      # Create an SSL context for the given options.
      #
      # @param [Hash] ssl_options The SSL options.
      # @return [Puma::MiniSSL::Context] The SSL context.
      # @raise [ArgumentError] If Puma lacks SSL or the key and certificate files are missing.
      def ssl_context_for(ssl_options)
        raise ArgumentError.new(SSL_SUPPORT_ERROR) unless Puma::HAS_SSL
        raise ArgumentError.new(SSL_OPTIONS_ERROR) unless valid_ssl_options?(ssl_options)

        Puma::MiniSSL::Context.new.tap do |context|
          context.key  = ssl_options[:private_key_file]
          context.cert = ssl_options[:cert_chain_file]
        end
      end

      # Check that the key and certificate files are provided.
      #
      # @param [Hash] ssl_options The SSL options.
      # @return [Boolean] True if the key and certificate files are provided.
      def valid_ssl_options?(ssl_options)
        ssl_options.to_h.values_at(:private_key_file, :cert_chain_file).all?
      end

      # Force +EventMachine::WebSocket+ to call the chain of trap handlers to
      # ensure other handlers, such as +RSpec+, can interrupt.
      def chain_trap_handlers
        EventMachine::WebSocket.singleton_class.prepend(ChainTrapHandlers)
      end

      # Convenience method for access the configuration object.
      #
      # @return [Configuration] The configuration object.
      def configuration
        PusherFake.configuration
      end
    end
  end
end
