# Be sure to restart your server when you modify this file.

# Configure parameters to be partially matched (e.g. passw matches password) and filtered from the log file.
# Use this to limit dissemination of sensitive information.
# See the ActiveSupport::ParameterFilter documentation for supported notations and behaviors.
Rails.application.config.filter_parameters += [
  :passw, :email, :secret, :token, :_key, :crypt, :salt, :certificate, :otp, :ssn, :cvv, :cvc
]

# 利用者の文章（録音のタイトル・ファイル名）をログに出さない（#14）。ほかの列は #31 で足す
Rails.application.config.filter_parameters += [ /\Atitle\z/, /\Afilename\z/, /\Aoriginal_filename\z/ ]
