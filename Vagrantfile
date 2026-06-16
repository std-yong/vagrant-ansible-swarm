Vagrant.configure("2") do |config|
  config.vm.box = "ubuntu/focal64"

  config.vm.provider "virtualbox" do |vb|
    vb.memory = "2048"
    vb.cpus   = 2
  end

  config.vm.define "manager" do |manager|
    manager.vm.hostname = "manager"
    manager.vm.network  "private_network", ip: "192.168.56.10"
    manager.vm.network  "forwarded_port", guest: 9000, host: 9000  # Portainer
    manager.vm.network  "forwarded_port", guest: 8081, host: 8081  # Visualizer
  end

  (1..2).each do |i|
    config.vm.define "worker#{i}" do |worker|
      worker.vm.hostname = "worker#{i}"
      worker.vm.network  "private_network", ip: "192.168.56.1#{i}"
    end
  end
end
