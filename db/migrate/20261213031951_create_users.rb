class CreateUsers < ActiveRecord::Migration[8.1]
  def change
    create_table :users do |t|
      t.string :name, null: false, limit: 50
      t.string :email, null: false, limit: 255
      # Google だけで作ったアカウントにはパスワードがないため NULL 可（HabitFlow technical-notes 98）
      t.string :password_digest

      t.timestamps
    end
    add_index :users, :email, unique: true
  end
end
