require "test_helper"

class AttachmentsTest < ActionDispatch::IntegrationTest
  def attachment_path_for(blob)
    get rails_blob_path(blob)
    URI(response.location).request_uri
  end

  test 'downloading an attachment' do
    get attachment_path_for(messages(:message2).attachments.first)

    assert_response :success
    assert_equal 'Hello', response.body
  end

  test 'an attachment without data is not found' do
    path = attachment_path_for(messages(:message2).attachments.first)
    ActiveStorage::FileBlob.delete_all

    get path
    assert_response :not_found
  end
end
