# frozen_string_literal: true

module PusherFake
  module Server
    # WebSocket connection over an IO.
    class Socket
      # Maximum number of bytes to read at once.
      READ_SIZE = 16_384

      # Create a new {Socket} object.
      #
      # @param [IO] io The underlying connection.
      def initialize(io)
        @io    = io
        @mutex = Mutex.new
        @state = Mutex.new

        @driver = WebSocket::Driver.server(self)
        @driver.on(:connect) { @driver.start }
        @driver.on(:message) { |event| @message&.call(event.data) }
        @driver.on(:close)   { finish }
      end

      # Define a callback for when the WebSocket handshake completes.
      def onopen
        @driver.on(:open) { |_event| yield }
      end

      # Define a callback for when a message is received.
      #
      # @yield [String] The message data.
      def onmessage(&block)
        @message = block
      end

      # Define a callback for when the connection closes.
      def onclose(&block)
        @close = block
      end

      # Send a text message.
      #
      # @param [String] data The message to send.
      def send(data)
        @driver.text(data)
      end

      # Write raw data to the IO, closing the connection if it fails.
      #
      # @param [String] data The data to write.
      def write(data)
        @mutex.synchronize { @io.write(data) }
      rescue IOError, SystemCallError
        finish
      end

      # Read from the IO until the connection ends.
      def run
        while (data = @io.readpartial(READ_SIZE))
          @driver.parse(data)
        end
      rescue IOError, SystemCallError
        nil
      ensure
        finish
      end

      # Close the connection.
      def close
        finish
      end

      private

      # Close the IO and call the close callback once.
      def finish
        callback = @state.synchronize { @close.tap { @close = nil } }

        @io.close unless @io.closed?

        callback&.call
      end
    end
  end
end
