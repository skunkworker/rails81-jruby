require "test_helper"

class PostsControllerTest < ActionDispatch::IntegrationTest
  setup do
    @post = posts(:one)
  end

  test "should get index" do
    get posts_url
    assert_response :success
  end

  test "should get new" do
    get new_post_url
    assert_response :success
  end

  test "should create post" do
    assert_difference("Post.count") do
      post posts_url, params: { post: { title: "Hello", body: "World", author: "Tester" } }
    end
    assert_redirected_to post_url(Post.first)
  end

  test "should not create invalid post" do
    assert_no_difference("Post.count") do
      post posts_url, params: { post: { title: "", body: "" } }
    end
    assert_response :unprocessable_entity
  end

  test "defaults author to Anonymous when blank" do
    post posts_url, params: { post: { title: "No author", body: "Body", author: "" } }
    assert_equal "Anonymous", Post.find_by(title: "No author").author
  end

  test "should show post" do
    get post_url(@post)
    assert_response :success
  end

  test "should get edit" do
    get edit_post_url(@post)
    assert_response :success
  end

  test "should update post" do
    patch post_url(@post), params: { post: { title: "Updated title" } }
    assert_redirected_to post_url(@post)
    assert_equal "Updated title", @post.reload.title
  end

  test "should destroy post" do
    assert_difference("Post.count", -1) do
      delete post_url(@post)
    end
    assert_redirected_to posts_url
  end
end
