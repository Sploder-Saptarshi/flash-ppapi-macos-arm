which brew java; brew install --quiet ghidra 2>&1 | tail -5; ls /opt/homebrew/Caskroom /opt/homebrew/opt 2>/dev/null | grep -i -E "ghidra|jdk"; java -version 2>&1|head -2
