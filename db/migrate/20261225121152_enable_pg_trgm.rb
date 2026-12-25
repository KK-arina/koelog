class EnablePgTrgm < ActiveRecord::Migration[8.1]
  # 日本語の全文検索（#49）で使う拡張。recordings の GIN インデックスより先に流す
  def change
    enable_extension "pg_trgm"
  end
end
