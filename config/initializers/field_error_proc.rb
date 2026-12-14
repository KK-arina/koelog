# エラーのある入力欄を、Rails は <div class="field_with_errors"> で包む。
# その div でレイアウトが崩れるので包まない。エラーの見た目と文は、各画面（shared/_form_field など）で付ける。
Rails.application.config.action_view.field_error_proc = proc { |html_tag, _instance| html_tag }
