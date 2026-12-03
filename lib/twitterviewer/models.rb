# frozen_string_literal: true

module TwitterViewer
  # Immutable value object built from an API response. Attributes use snake_case; unknown fields are ignored,
  # so new API fields do not break older clients.
  class Model
    class << self
      def attributes
        @attributes ||= superclass.respond_to?(:attributes) ? superclass.attributes.dup : {}
      end

      # Builds an instance from a decoded JSON object.
      def from_hash(hash)
        raise UnexpectedResponseError, "Unexpected API response: #{name} is not an object" unless hash.is_a?(Hash)

        new(attributes.to_h { |attr, options| [attr, read(hash, options)] })
      end

      private

      # type: a Model class, :time, or nil for plain JSON values. A missing required field raises.
      def attribute(attr, type = nil, key: nil, list: false, optional: false)
        key ||= attr.to_s.gsub(/_([a-z])/) { Regexp.last_match(1).upcase }
        attributes[attr] = { key: key, type: type, list: list, optional: optional }.freeze
        attr_reader attr
      end

      def read(hash, options)
        key = options[:key]
        raise UnexpectedResponseError, "Unexpected API response: #{name}.#{key} is missing" unless
          options[:optional] || hash.key?(key)

        value = hash[key]
        return value if value.nil?
        return value.map { |item| cast(item, options[:type]) }.freeze if options[:list]

        cast(value, options[:type])
      end

      def cast(value, type)
        case type
        when nil then value
        when :time then Time.iso8601(value)
        when :self then from_hash(value)
        else type.from_hash(value)
        end
      rescue ArgumentError, TypeError
        raise UnexpectedResponseError, "Unexpected API response: invalid value #{value.inspect}"
      end
    end

    def initialize(values)
      values.each { |attr, value| instance_variable_set(:"@#{attr}", value) }
      freeze
    end

    def to_h
      self.class.attributes.keys.to_h { |attr| [attr, public_send(attr)] }
    end

    def ==(other)
      other.class == self.class && other.to_h == to_h
    end
    alias eql? ==

    def hash
      [self.class, to_h].hash
    end

    def inspect
      "#<#{self.class.name} #{to_h.map { |k, v| "#{k}=#{v.inspect}" }.join(' ')}>"
    end
  end

  # The short form of an X account.
  class UserLite < Model
    # Returns a User when the object carries the full profile.
    def self.from_hash(hash)
      return User.from_hash(hash) if equal?(UserLite) && hash.is_a?(Hash) && hash.key?("followers") && hash.key?("bio")

      super
    end

    attribute :id
    attribute :handle
    attribute :name
    attribute :avatar_url
    attribute :verified
    # "blue", "business", "government" or nil.
    attribute :verified_type
    attribute :protected
  end

  # The full profile of an X account.
  class User < UserLite
    attribute :banner_url
    attribute :bio
    attribute :location
    attribute :website
    attribute :followers
    attribute :following
    attribute :posts_count
    attribute :likes_count
    attribute :media_count
    attribute :created_at, :time
    attribute :pinned_tweet_ids
  end

  # One rendition of a video or GIF.
  class VideoVariant < Model
    attribute :url
    attribute :content_type
    attribute :bitrate
    attribute :width
    attribute :height
  end

  # A photo, video or GIF attached to a post.
  class Media < Model
    attribute :id
    # "photo", "video" or "gif".
    attribute :kind
    # Photo address; cover image for video and GIF.
    attribute :url
    attribute :width
    attribute :height
    attribute :alt_text
    attribute :duration_ms
    attribute :variants, VideoVariant, list: true
  end

  # A long-form X article.
  class Article < Model
    attribute :id
    attribute :title
    attribute :markdown
    attribute :cover_url
    attribute :url
  end

  # One choice of a poll.
  class PollOption < Model
    attribute :label
    attribute :votes
  end

  # A poll attached to a post.
  class Poll < Model
    attribute :options, PollOption, list: true
    attribute :total_votes
    attribute :ends_at, :time
    attribute :ended
  end

  # A link preview card.
  class Card < Model
    attribute :url
    attribute :title
    attribute :description
    attribute :domain
    attribute :image_url
  end

  # The post a reply answers.
  class ReplyTarget < Model
    attribute :tweet_id
    attribute :handle
  end

  # A post on X.
  class Tweet < Model
    attribute :id
    attribute :url
    attribute :author, UserLite
    attribute :text
    attribute :lang
    attribute :created_at, :time
    attribute :reply_count
    attribute :repost_count
    attribute :like_count
    attribute :quote_count
    attribute :bookmark_count
    attribute :view_count
    attribute :media, Media, list: true
    attribute :quoted, :self
    attribute :reposted_by, UserLite
    attribute :in_reply_to, ReplyTarget
    attribute :conversation_id
    attribute :pinned
    attribute :article, Article, optional: true
    attribute :poll, Poll, optional: true
    attribute :card, Card, optional: true
    attribute :community_note, optional: true
    attribute :sensitive, optional: true
  end

  # Credits used by one call. 1 credit = 1 post returned.
  class Billing < Model
    attribute :charged
    # Credits left; a very large fixed number for unlimited accounts.
    attribute :remaining
  end

  # A converted post, thread, conversation or profile.
  class ConvertResult < Model
    # "post", "thread", "conversation" or "profile".
    attribute :kind
    attribute :title
    attribute :source_url
    # A User when the full profile is available, otherwise a UserLite.
    attribute :author, UserLite
    attribute :markdown
    attribute :text
    attribute :posts, Tweet, list: true
    # Filled only for the conversation scope.
    attribute :replies, Tweet, list: true
    attribute :posts_returned
    attribute :word_count
    attribute :credits, Billing
  end

  # Replies under a post.
  class RepliesResult < Model
    attribute :source_url
    attribute :replies, Tweet, list: true
    # Number of replies. Quoted posts are not counted here but are charged.
    attribute :posts_returned
    attribute :credits, Billing
  end

  # This month's subscription credits.
  class PlanCredits < Model
    attribute :remaining
    attribute :granted
    attribute :expires_at, :time
  end

  # Credits that never expire, including the sign-up credits.
  class PurchasedCredits < Model
    attribute :remaining
  end

  # Credit balance by source.
  class CreditBalance < Model
    attribute :total
    attribute :unlimited
    attribute :plan, PlanCredits
    attribute :purchased, PurchasedCredits
  end
end
