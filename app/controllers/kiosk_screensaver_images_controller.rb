# Adds, pauses and removes the pictures the kiosk screensaver floats around (Settings → Kiosk).
class KioskScreensaverImagesController < ApplicationController
  before_action :require_admin

  def create
    files = Array(params[:images]).compact_blank
    return redirect_to(settings_section_path('kiosk'), alert: 'Choose at least one image.') if files.empty?

    errors = files.filter_map { |file| upload_error(file) }
    added = files.size - errors.size
    notice = "#{added} #{'image'.pluralize(added)} added." if added.positive?
    redirect_to settings_section_path('kiosk'), notice:, alert: errors.presence&.join(' ')
  end

  # Turns a picture on or off for the screensaver without deleting it.
  def update
    image = KioskScreensaverImage.find(params.expect(:id))
    image.update!(enabled: ActiveModel::Type::Boolean.new.cast(params[:enabled]) || false)
    notice = image.enabled? ? 'Image back in the screensaver.' : 'Image paused; the screensaver will skip it.'
    redirect_to settings_section_path('kiosk'), notice:
  end

  def destroy
    KioskScreensaverImage.find(params.expect(:id)).destroy!
    redirect_to settings_section_path('kiosk'), notice: 'Image removed.'
  end

  private

  def upload_error(file)
    image = KioskScreensaverImage.new(image: file)
    return nil if image.save

    "#{file.original_filename}: #{image.errors.full_messages.to_sentence}."
  end
end
