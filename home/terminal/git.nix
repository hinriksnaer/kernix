# Git configuration -- shared across all profiles.
# Reads user identity from kernix config.
{host, ...}: {
  programs.git = {
    enable = true;
    signing = {
      # SSH signing: the private key stays in the Bitwarden SSH agent,
      # only the public key is referenced here.
      format = "ssh";
      key = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIJKH7w/PW+dg6EsbmlxgkEr3UY3Zzg6Lm2Nivd0zzgA3 github";
      signByDefault = true;
      # Trust our own signing key locally so `git log --show-signature`
      # and `git verify-commit` can verify our commits.
      allowedSigners = "${host.git.email} ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIJKH7w/PW+dg6EsbmlxgkEr3UY3Zzg6Lm2Nivd0zzgA3 github";
    };
    settings = {
      user.name = host.git.name;
      user.email = host.git.email;
      core.editor = "nvim";
      init.defaultBranch = "main";
      pull.rebase = false;
      # Stacked branches: rebasing/amending low in a stack moves every
      # branch above it along (lazygit builds on this, see its
      # Stacked_Branches docs).
      rebase.updateRefs = true;
    };
  };

  # delta as git's pager, so `git diff`/`git show`/`git log -p` in the shell
  # render the same way as the lazygit diff panel (lazygit.nix runs plain
  # `delta`, which reads these options). This is the single place to
  # restyle diffs.
  programs.delta = {
    enable = true;
    enableGitIntegration = true;
    options = {
      line-numbers = true;

      # Minimal chrome: no boxes around hunk headers, no column rules.
      # (No `navigate`: it adds file/hunk markers that also show up inside
      # lazygit, where its n/N jumping does not work.)
      file-style = "bold yellow";
      file-decoration-style = "yellow ul";
      hunk-header-style = "line-number syntax";
      hunk-header-decoration-style = "omit";
      line-numbers-left-format = "{nm:>4} ";
      line-numbers-right-format = "│{np:>4} ";

      # Side-by-side (lazygit's second view, or `delta -s`): wrap long lines
      # fully, continuation left-aligned, and no wrap glyphs (the defaults
      # ↴ / … run into the text).
      wrap-max-lines = "unlimited";
      wrap-right-percent = "1";
      wrap-left-symbol = " ";
      wrap-right-symbol = " ";
      wrap-right-prefix-symbol = " ";
    };
  };
}
