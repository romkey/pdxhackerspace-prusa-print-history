require 'test_helper'

class KioskScreensaverImagesControllerTest < ActionDispatch::IntegrationTest
  def png_upload(name = 'cat.png')
    Rack::Test::UploadedFile.new(StringIO.new("\x89PNG\r\n\x1A\n".b), 'image/png', original_filename: name)
  end

  test 'admins upload screensaver images and see them on the kiosk settings page' do
    login_as(users(:admin))

    assert_difference -> { KioskScreensaverImage.count }, 2 do
      post kiosk_screensaver_images_path, params: { images: [png_upload('a.png'), png_upload('b.png')] }
    end
    assert_redirected_to settings_section_path('kiosk')

    get settings_section_path('kiosk')

    assert_select 'img.img-thumbnail', count: 2
    assert_select 'input[name=?]', 'settings[kiosk_clear_location]'
  end

  test 'files that are not pictures are refused' do
    login_as(users(:admin))
    upload = Rack::Test::UploadedFile.new(StringIO.new('text'), 'text/plain', original_filename: 'notes.txt')

    assert_no_difference -> { KioskScreensaverImage.count } do
      post kiosk_screensaver_images_path, params: { images: [upload] }
    end
    assert_match(/notes\.txt/, flash[:alert])
  end

  test 'admins pause an image and turn it back on' do
    login_as(users(:admin))
    image = KioskScreensaverImage.create!(image: { io: StringIO.new('png'), filename: 'cat.png',
                                                   content_type: 'image/png' })

    assert image.enabled?, 'images start in use'

    patch kiosk_screensaver_image_path(image), params: { enabled: '0' }

    assert_redirected_to settings_section_path('kiosk')
    assert_not image.reload.enabled?

    get settings_section_path('kiosk')

    assert_select "input[type=checkbox]##{ActionView::RecordIdentifier.dom_id(image, :enabled)}:not([checked])"

    patch kiosk_screensaver_image_path(image), params: { enabled: %w[0 1] }

    assert image.reload.enabled?
  end

  test 'only admins can pause an image' do
    login_as(users(:viewer))
    image = KioskScreensaverImage.create!(image: { io: StringIO.new('png'), filename: 'cat.png',
                                                   content_type: 'image/png' })

    patch kiosk_screensaver_image_path(image), params: { enabled: '0' }

    assert_response :forbidden
    assert image.reload.enabled?
  end

  test 'admins remove an image' do
    login_as(users(:admin))
    image = KioskScreensaverImage.create!(image: { io: StringIO.new('png'), filename: 'cat.png',
                                                   content_type: 'image/png' })

    delete kiosk_screensaver_image_path(image)

    assert_redirected_to settings_section_path('kiosk')
    assert_not KioskScreensaverImage.exists?(image.id)
  end

  test 'members cannot manage screensaver images' do
    login_as(users(:viewer))

    post kiosk_screensaver_images_path, params: { images: [png_upload] }

    assert_response :forbidden
    assert_equal 0, KioskScreensaverImage.count
  end

  test 'admins set the clear location' do
    login_as(users(:admin))

    patch settings_section_path('kiosk'), params: { settings: { kiosk_clear_location: ' Pickup shelf ' } }

    assert_redirected_to settings_section_path('kiosk')
    assert_equal 'Pickup shelf', Setting.kiosk_clear_location
  end
end
