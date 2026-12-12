-- Extra autostart processes.
-- o.launch_on_start("my-service")

-- Open SpazVault on desktop login; continuous sync is handled by the headless service.
o.launch_on_start("/usr/bin/obsidian 'obsidian://open?path=%2Fhome%2Fspazjibo%2FDocuments%2FSpazVault'")
