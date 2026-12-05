# /kiosk: a full-screen, auto-updating board for a wall monitor in the shop (a Raspberry Pi on
# the internal network). Tiles update over the :kiosk Turbo Stream; the page also re-fetches
# #board periodically and after every reconnect, so it heals itself after a dropped socket.
class KioskController < ApplicationController
  layout 'kiosk'

  before_action :require_login_or_internal
  before_action :no_store

  def show
    @presenter = KioskPresenter.new
  end

  def board
    @presenter = KioskPresenter.new
    response.headers['X-App-Version'] = helpers.app_version
    render turbo_stream: turbo_stream.replace('kiosk_board', partial: 'kiosk/board',
                                                             locals: { presenter: @presenter })
  end

  private

  def no_store
    response.headers['Cache-Control'] = 'no-store'
  end
end
