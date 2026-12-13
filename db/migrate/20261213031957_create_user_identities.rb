class CreateUserIdentities < ActiveRecord::Migration[8.1]
  def change
    create_table :user_identities do |t|
      # 下の UNIQUE (user_id, provider) の先頭列が user_id なので、単独のインデックスは作らない
      t.references :user, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.string :provider, null: false, limit: 30
      t.string :uid, null: false, limit: 255

      t.timestamps
    end
    # 同じ Google / LINE アカウントを2人に紐付けない
    add_index :user_identities, %i[provider uid], unique: true
    # 1人につき各サービス1つまで
    add_index :user_identities, %i[user_id provider], unique: true
  end
end
