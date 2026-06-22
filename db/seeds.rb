# Idempotent sample blog content. Run with `bin/rails db:seed`.
posts = [
  {
    title: "Welcome to the Demo Blog",
    author: "Ada Lovelace",
    body: <<~BODY
      This is a small demo blog built with Rails 8.1, Hotwire, and Tailwind CSS.

      There is no authentication — anyone can create, edit, and delete posts. It is
      meant purely as a starting point for experimentation, so feel free to break things.
    BODY
  },
  {
    title: "Why Rails Still Feels Productive",
    author: "Grace Hopper",
    body: <<~BODY
      Convention over configuration means you spend less time wiring boilerplate and
      more time building the thing you actually care about.

      With the Solid trifecta (Solid Cache, Solid Queue, Solid Cable) and Propshaft,
      a default Rails app ships with batteries included and very few moving parts.
    BODY
  },
  {
    title: "Styling with Tailwind v4",
    author: "Alan Turing",
    body: <<~BODY
      Tailwind's utility-first approach keeps styling close to the markup. The
      tailwindcss-rails gem watches your templates and rebuilds the stylesheet on the fly.

      Run `bin/dev` to start the server alongside the CSS watcher during development.
    BODY
  },
  {
    title: "Hotwire Without the Build Step",
    author: "Katherine Johnson",
    body: <<~BODY
      Turbo and Stimulus are delivered through import maps, so there is no Node build
      pipeline to maintain for JavaScript.

      You get fast, SPA-like navigation and modest sprinkles of interactivity while
      keeping the asset story refreshingly simple.
    BODY
  },
  {
    title: "Ideas for Extending This Demo",
    author: "Anonymous",
    body: <<~BODY
      A few directions you could take this from here:

      - Add comments to each post
      - Introduce tags or categories
      - Layer in authentication so only authors can edit their own posts
      - Add full-text search across posts
    BODY
  }
]

posts.each do |attrs|
  Post.find_or_create_by!(title: attrs[:title]) do |post|
    post.author = attrs[:author]
    post.body = attrs[:body]
  end
end

puts "Seeded #{Post.count} posts."
