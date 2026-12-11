env_file = File.exist?(".env") ? ".env" : ".env.example"
env_vars = {}
File.readlines(env_file).each do |line|
  line = line.strip
  next if line.empty? || line.start_with?("#")
  key, val = line.split("=", 2)
  env_vars[key.strip] = val.strip.gsub(/\A"|"\Z/, '') if key && val
end

vm_name = env_vars["VM_NAME"] || "lempAngel"

Vagrant.configure("2") do |config|
  config.vm.box = "debian/bookworm64"
  config.vm.hostname = vm_name

  config.vm.network "forwarded_port", guest: 80, host: 8080
  config.vm.network "forwarded_port", guest: 443, host: 8443

  config.vm.synced_folder ".", "/vagrant"

  config.vm.provider "virtualbox" do |vb|
    vb.name = vm_name
    vb.memory = "2048"
    vb.cpus = 2
  end

  config.vm.provision "shell", path: "provision/lemp.sh"
  config.vm.provision "shell", path: "provision/wordpress.sh"
  config.vm.provision "shell", path: "provision/https.sh"
  config.vm.provision "shell", path: "provision/security.sh"
end
