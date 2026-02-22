(progn
  (unless (file-exists-p manifest-file)
    (user-error "Manifest file not found: %s" manifest-file))
  (let* ((json-object-type 'alist)
         (json-array-type 'list)
         (json-key-type 'symbol)
         (manifest (json-read-file manifest-file))
         (elisp-packages (alist-get 'elispPackages manifest))
         (exec-packages (alist-get 'executablePackages manifest))
         (info-path (alist-get 'infoPath manifest))
         (native-load-path (alist-get 'nativeLoadPath manifest))
         (new-paths (mapcar #'cdr elisp-packages))
         (new-exec-paths (mapcar #'identity exec-packages)))
    ;; Filter out old twist package paths from load-path.
    ;; Twist packages live under /nix/store/.../share/emacs/site-lisp/
    ;; Built-in paths contain /share/emacs/<version>/lisp/ and are kept.
    (setq load-path
          (append new-paths
                  (seq-remove
                   (lambda (p)
                     (and (string-prefix-p "/nix/store/" p)
                          (string-match-p "/share/emacs/site-lisp/" p)))
                   load-path)))
    (delete-dups load-path)
    ;; Update exec-path similarly
    (when new-exec-paths
      (setq exec-path
            (append new-exec-paths
                    (seq-remove
                     (lambda (p)
                       (and (string-prefix-p "/nix/store/" p)
                            (not (string-match-p "/emacs-[0-9]" p))))
                     exec-path)))
      (delete-dups exec-path))
    ;; Update Info-directory-list for manuals
    (when info-path
      (require 'info)
      (setq Info-directory-list
            (cons info-path
                  (seq-remove
                   (lambda (p)
                     (and (string-prefix-p "/nix/store/" p)
                          (string-match-p "/share/info\\'" p)
                          ;; Keep Emacs's own info dir
                          (not (string-match-p "/emacs-[0-9]" p))))
                   Info-directory-list)))
      (delete-dups Info-directory-list))
    ;; Update native-comp-eln-load-path for native compilation cache
    (when (and native-load-path (boundp 'native-comp-eln-load-path))
      (setq native-comp-eln-load-path
            (cons native-load-path
                  (seq-remove
                   (lambda (p)
                     (and (string-prefix-p "/nix/store/" p)
                          (string-match-p "/share/emacs/native-lisp/" p)))
                   native-comp-eln-load-path)))
      (delete-dups native-comp-eln-load-path))
    ;; Reload autoloads from new paths
    (dolist (path new-paths)
      (dolist (f (directory-files path t "-autoloads\\.el\\'"))
        (load f t t)))
    (message "twist: reloaded %d package paths from manifest" (length new-paths))))
