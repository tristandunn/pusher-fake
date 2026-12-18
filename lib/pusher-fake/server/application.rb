# frozen_string_literal: true

module PusherFake
  module Server
    # The fake web application.
    class Application
      CHANNEL_FILTER_ERROR = "user_count may only be requested for presence " \
                             "channels - please supply filter_by_prefix " \
                             "beginning with presence-"

      CHANNEL_USER_COUNT_ERROR = "Cannot retrieve the user count unless the " \
                                 "channel is a presence channel"

      REQUEST_PATHS = {
        %r{\A/apps/:id/batch_events\z}           => :batch_events,
        %r{\A/apps/:id/events\z}                 => :events,
        %r{\A/apps/:id/channels\z}               => :channels,
        %r{\A/apps/:id/channels/([^/]+)\z}       => :channel,
        %r{\A/apps/:id/channels/([^/]+)/users\z} => :users
      }.freeze

      # Process an API request.
      #
      # @param [Hash] environment The request environment.
      # @return [Rack::Response] A successful response.
      def self.call(environment)
        request  = Rack::Request.new(environment)
        response = response_for(request)

        Rack::Response.new(JSON.generate(response)).finish
      rescue StandardError => error
        Rack::Response.new(error.message, 400).finish
      end

      # Emit batch events with data to the requested channel(s).
      #
      # @param [Rack::Request] request The HTTP request.
      # @return [Hash] An empty hash.
      def self.batch_events(request)
        batch = JSON.parse(request.body.read)["batch"]
        batch.each do |event|
          send_event(event)
        end

        {}
      end

      # Emit an event with data to the requested channel(s).
      #
      # @param [Rack::Request] request The HTTP request.
      # @return [Hash] An empty hash.
      def self.events(request)
        event = JSON.parse(request.body.read)

        send_event(event)

        {}
      end

      # Return a hash of channel information.
      #
      # Occupied status is always included. A user count may be requested for
      # presence channels.
      #
      # @param [String] name The channel name.
      # @param [Rack::Request] request The HTTP request.
      # @return [Hash] A hash of channel information.
      def self.channel(name, request)
        count = request.params["info"].to_s.split(",").include?("user_count")

        raise CHANNEL_USER_COUNT_ERROR if invalid_channel_to_count?(name, count)

        channel     = Channel.channels[name]
        connections = channel ? channel.connections : []

        result = { occupied: connections.any? }
        result[:user_count] = connections.size if count
        result
      end

      # Returns a hash of occupied channels, optionally filtering with a
      # prefix. When filtering to presence channels, the user count may also
      # be requested.
      #
      # @param [Rack::Request] request The HTTP request.
      # @return [Hash] A hash of occupied channels.
      #
      # rubocop:disable-next Metrics/AbcSize
      def self.channels(request)
        count  = request.params["info"].to_s.split(",").include?("user_count")
        prefix = request.params["filter_by_prefix"].to_s

        raise CHANNEL_FILTER_ERROR if invalid_channel_to_count?(prefix, count)

        PusherFake::Channel
          .channels
          .each_with_object(channels: {}) do |(name, channel), result|
            next unless name.start_with?(prefix)

            channels = result[:channels].merge!(name => {})
            channels[name][:user_count] = channel.connections.size if count
          end
      end

      # Attempt to provide a response for the provided request.
      #
      # @param [Rack::Request] request The HTTP request.
      # @return [Hash] A response hash.
      def self.response_for(request)
        id = PusherFake.configuration.app_id

        REQUEST_PATHS.each do |path, method|
          matcher = Regexp.new(path.to_s.sub(":id", id))
          matches = matcher.match(request.path)

          next if matches.nil?

          arguments = [matches[1], request].compact

          return public_send(method, *arguments)
        end

        raise "Unknown path: #{request.path}"
      end

      # Returns a hash of the IDs for the users in the channel.
      #
      # @param [String] name The channel name.
      # @return [Hash] A hash of user IDs.
      def self.users(name, _request = nil)
        channels = PusherFake::Channel.channels || {}
        channel  = channels[name]

        if channel
          users = channel.connections.map do |connection|
            { id: connection.id }
          end
        end

        { users: users || [] }
      end

      # @return [Boolean]
      def self.invalid_channel_to_count?(name, includes_count)
        includes_count && !name.start_with?(Channel::PRESENCE_CHANNEL_PREFIX)
      end
      private_class_method :invalid_channel_to_count?

      # Emit an event with data to the requested channel(s).
      #
      # @param [Hash] event The raw event JSON.
      def self.send_event(event)
        data     = parse_event_data(event["data"])
        channels = Array(event["channels"] || event["channel"])
        channels.each do |channel_name|
          channel = Channel.factory(channel_name)
          channel.emit(event["name"], data, socket_id: event["socket_id"])
        end
      end
      private_class_method :send_event

      # Parse event data as JSON, falling back to the raw value if invalid.
      #
      # @param [String] data The raw event data.
      # @return [Object] The parsed data, or the raw data if not valid JSON.
      def self.parse_event_data(data)
        JSON.parse(data)
      rescue JSON::ParserError, TypeError
        data
      end
      private_class_method :parse_event_data
    end
  end
end
