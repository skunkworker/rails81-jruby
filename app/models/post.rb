class Post < ApplicationRecord
  validates :title, presence: true
  validates :body, presence: true

  before_validation { self.author = "Anonymous" if author.blank? }

  default_scope { order(created_at: :desc) }

  def excerpt(length = 160)
    body.to_s.squish.truncate(length)
  end
end
