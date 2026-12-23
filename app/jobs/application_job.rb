class ApplicationJob < ActiveJob::Base
  # ジョブの引数は ID だけにして、perform の中で find する
  # 待っている間にレコードが削除されていたら、やることがないので静かに終わる
  discard_on ActiveRecord::RecordNotFound
end
