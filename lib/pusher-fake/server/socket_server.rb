# frozen_string_literal: true

module PusherFake
  module Server
    # Threaded TCP server yielding a {Socket} for each connection.
    class SocketServer
      TLS_OPTIONS_ERROR = "The :tls_options socket option must include " \
                          ":private_key_file and :cert_chain_file when " \
                          ":secure is enabled."

      # Create a new {SocketServer} object.
      #
      # @param [Hash] options The socket options.
      # @option options [String] :host The host to listen on.
      # @option options [Integer] :port The port to listen on.
      # @option options [Boolean] :secure Enable TLS.
      # @option options [Hash] :tls_options The +:private_key_file+ and
      #   +:cert_chain_file+ paths, required when +:secure+ is enabled.
      # @yield [Socket] Each accepted connection.
      def initialize(options, &block)
        @block   = block
        @mutex   = Mutex.new
        @options = options
        @sockets = []
        @stopped = false
      end

      # Accept connections until the server is stopped.
      def run
        @server = TCPServer.new(@options[:host], @options[:port])

        loop { accept(@server.accept) }
      rescue IOError, Errno::EBADF
        nil
      ensure
        stop
      end

      # Stop listening and close all open connections.
      def stop
        @server&.close

        sockets = @mutex.synchronize do
          @stopped = true
          @sockets.dup
        end

        sockets.each(&:close)
      end

      private

      # Serve the client in a new thread.
      #
      # @param [TCPSocket] client The accepted connection.
      def accept(client)
        Thread.new { serve(client) }
      end

      # Perform the handshake, yield the socket, and read until it closes.
      #
      # @param [TCPSocket] client The accepted connection.
      def serve(client)
        track(client)

        socket = Socket.new(secure(client))

        track(socket)
        @block.call(socket)
        socket.run
      rescue StandardError => error
        PusherFake.log("SOCKET FAILED: #{error.class}: #{error.message}")
      ensure
        release(client, socket)
      end

      # Track a connection, closing it if the server has stopped.
      #
      # @param [#close] connection The connection to track.
      def track(connection)
        stopped = @mutex.synchronize do
          @sockets << connection
          @stopped
        end

        connection.close if stopped
      end

      # Stop tracking the connections for a client and close them.
      #
      # @param [TCPSocket] client The accepted connection.
      # @param [Socket, nil] socket The WebSocket, if one was created.
      def release(client, socket)
        @mutex.synchronize { @sockets -= [client, socket] }

        socket&.close
        client.close unless client.closed?
      end

      # Wrap the client with TLS if enabled.
      #
      # @param [TCPSocket] client The accepted connection.
      # @return [TCPSocket, OpenSSL::SSL::SSLSocket] The client, or the TLS socket.
      def secure(client)
        return client unless @options[:secure]

        OpenSSL::SSL::SSLSocket.new(client, ssl_context).tap do |ssl|
          ssl.sync_close = true
          ssl.accept
        end
      end

      # Create the TLS context from the key and certificate files.
      #
      # @return [OpenSSL::SSL::SSLContext] The TLS context.
      # @raise [ArgumentError] If the key and certificate files are missing.
      def ssl_context
        @ssl_context ||= OpenSSL::SSL::SSLContext.new.tap do |context|
          tls = @options[:tls_options].to_h

          unless tls.values_at(:private_key_file, :cert_chain_file).all?
            raise ArgumentError.new(TLS_OPTIONS_ERROR)
          end

          context.key  = OpenSSL::PKey.read(File.read(tls[:private_key_file]))
          context.cert = OpenSSL::X509::Certificate.new(File.read(tls[:cert_chain_file]))
        end
      end
    end
  end
end
