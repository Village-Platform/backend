# Admin dashboard browsers were platform "web". "web" now names the PWA outside an iPhone, so they
# become "dashboard" (Device). Plain SQL: the model may change again; this must not.
class RenameWebDevicesToDashboard < ActiveRecord::Migration[8.1]
  def up
    execute "UPDATE devices SET platform = 'dashboard' WHERE platform = 'web'"
  end

  def down
    # Only dashboard rows can go back: a PWA "web" row has no older name but "ios".
    execute "UPDATE devices SET platform = 'ios' WHERE platform = 'web'"
    execute "UPDATE devices SET platform = 'web' WHERE platform = 'dashboard'"
  end
end
