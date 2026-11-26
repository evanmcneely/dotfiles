return {
  -- WezTerm integration
  {
    "mrjones2014/smart-splits.nvim",
    lazy = false,
    config = function()
      -- smart-splits has no Rex backend, so at nvim's edge hand focus to the neighbouring Rex pane
      -- Newer Rex panes identify themselves with REX_BLOCK instead of REX_SESSION.
      local in_rex = vim.env.TERM_PROGRAM == "rex" and (vim.env.REX_BLOCK or vim.env.REX_SESSION)
      require("smart-splits").setup {
        move = {
          at_edge = in_rex and function(ctx)
            local command = { "rex", "focus", ctx.direction }
            if vim.env.REX_SESSION then
              vim.list_extend(command, { "-s", vim.env.REX_SESSION })
            end
            vim.system(command)
          end or "wrap",
        },
      }

      vim.keymap.set("n", "<C-h>", require("smart-splits").move_cursor_left)
      vim.keymap.set("n", "<C-j>", require("smart-splits").move_cursor_down)
      vim.keymap.set("n", "<C-k>", require("smart-splits").move_cursor_up)
      vim.keymap.set("n", "<C-l>", require("smart-splits").move_cursor_right)
    end,
  },

  {
    "eero-lehtinen/oklch-color-picker.nvim",
    enabled = false,
    event = "VeryLazy",
    version = "*",
    keys = {
      -- One handed keymap recommended, you will be using the mouse
      {
        "<leader>v",
        function()
          require("oklch-color-picker").pick_under_cursor()
        end,
        desc = "Color pick under cursor",
      },
    },
    opts = {
      highlight = {
        disable_builtin_lsp_colors = false,
      },
    },
    config = function(_, opts)
      require("oklch-color-picker").setup(opts)

      vim.api.nvim_create_autocmd("LspAttach", {
        group = vim.api.nvim_create_augroup("oklch-disable-builtin-lsp-colors", { clear = true }),
        callback = function(data)
          if vim.lsp.document_color then
            vim.lsp.document_color.enable(false, { bufnr = data.buf })
          end
        end,
      })
    end,
  },

  -- easily open and join statements to multiple and single lines
  { "AndrewRadev/splitjoin.vim", event = "BufReadPost" },

  -- add marks to sign column
  { "kshenoy/vim-signature", event = "BufReadPre" },

  { "matze/vim-move", event = "BufReadPost" },

  {
    "stevearc/oil.nvim",
    event = "VeryLazy",
    dependencies = { "nvim-tree/nvim-web-devicons" },
    config = function()
      require("oil").setup {
        view_options = {
          show_hidden = true,
        },
        -- Leave CTRL-h/l to smart-splits instead of opening a split and refreshing
        keymaps = {
          ["<C-h>"] = false,
          ["<C-l>"] = false,
        },
        float = {
          padding = 5,
        },
      }

      -- Open parent directory in popup
      vim.keymap.set("n", "<leader>e", require("oil").toggle_float, { desc = "Open parent directory" })
    end,
  },

  -- search/replace in multiple files
  {
    "MagicDuck/grug-far.nvim",
    opts = { headerMaxWidth = 80 },
    cmd = "GrugFar",
    keys = {
      {
        "<leader>sr",
        function()
          local grug = require "grug-far"
          local ext = vim.bo.buftype == "" and vim.fn.expand "%:e"
          grug.open {
            transient = true,
            prefills = {
              filesFilter = ext and ext ~= "" and "*." .. ext or nil,
            },
          }
        end,
        mode = { "n", "v" },
        desc = "Search and Replace",
      },
    },
  },

  -- git signs highlights text that has changed since the list
  -- git commit, and also lets you interactively stage & unstage
  -- hunks in a commit.
  {
    "lewis6991/gitsigns.nvim",
    event = "VeryLazy",
    version = false,
    opts = {
      signs = {
        add = { text = "▎" },
        change = { text = "▎" },
        delete = { text = "" },
        topdelete = { text = "" },
        changedelete = { text = "▎" },
        untracked = { text = "▎" },
      },
      signs_staged = {
        add = { text = "▎" },
        change = { text = "▎" },
        delete = { text = "" },
        topdelete = { text = "" },
        changedelete = { text = "▎" },
        untracked = { text = "▎" },
      },
      on_attach = function(buffer)
        local gs = require "gitsigns"

        local function map(mode, l, r, desc)
          vim.keymap.set(mode, l, r, { buffer = buffer, desc = desc })
        end

        -- stylua: ignore start
        map("n", "]h", function()
          if vim.wo.diff then
            vim.cmd.normal({ "]c", bang = true })
          else
            gs.nav_hunk("next")
          end
        end, "Next Hunk")
        map("n", "[h", function()
          if vim.wo.diff then
            vim.cmd.normal({ "[c", bang = true })
          else
            gs.nav_hunk("prev")
          end
        end, "Prev Hunk")
        map("n", "]H", function() gs.nav_hunk("last") end, "Last Hunk")
        map("n", "[H", function() gs.nav_hunk("first") end, "First Hunk")
        map({ "n", "v" }, "<leader>gha", ":Gitsigns stage_hunk<CR>", "Stage Hunk")
        map({ "n", "v" }, "<leader>ghr", ":Gitsigns reset_hunk<CR>", "Reset Hunk")
        map("n", "<leader>ga", gs.stage_buffer, "Stage Buffer")
        map("n", "<leader>ghu", gs.undo_stage_hunk, "Undo Stage Hunk")
        map("n", "<leader>gr", gs.reset_buffer, "Reset Buffer")
        map("n", "<leader>ghp", gs.preview_hunk_inline, "Preview Hunk Inline")
        map("n", "<leader>gB", function() gs.blame() end, "Blame Buffer")
        map("n", "<leader>gb", "<cmd>Gitsigns toggle_current_line_blame<cr>", "Toggle line blame")
      end,
    },
  },

  -- better diagnostics list and others
  {
    "folke/trouble.nvim",
    enabled = false, -- see if I really need/want this
    cmd = { "Trouble" },
    opts = {
      modes = {
        lsp = {
          win = { position = "right" },
        },
      },
    },
    keys = {
      { "<leader>xx", "<cmd>Trouble diagnostics toggle<cr>", desc = "Diagnostics (Trouble)" },
      { "<leader>xX", "<cmd>Trouble diagnostics toggle filter.buf=0<cr>", desc = "Buffer Diagnostics (Trouble)" },
      { "<leader>xL", "<cmd>Trouble loclist toggle<cr>", desc = "Location List (Trouble)" },
      { "<leader>xQ", "<cmd>Trouble qflist toggle<cr>", desc = "Quickfix List (Trouble)" },
      {
        "[q",
        function()
          if require("trouble").is_open() then
            require("trouble").prev { skip_groups = true, jump = true }
          else
            local ok, err = pcall(vim.cmd.cprev)
            if not ok then
              vim.notify(err, vim.log.levels.ERROR)
            end
          end
        end,
        desc = "Previous Trouble/Quickfix Item",
      },
      {
        "]q",
        function()
          if require("trouble").is_open() then
            require("trouble").next { skip_groups = true, jump = true }
          else
            local ok, err = pcall(vim.cmd.cnext)
            if not ok then
              vim.notify(err, vim.log.levels.ERROR)
            end
          end
        end,
        desc = "Next Trouble/Quickfix Item",
      },
    },
  },

  {
    "sindrets/diffview.nvim",
    event = "VeryLazy",
    opts = function()
      local layout = vim.env.NVIM_DIFFVIEW_LAYOUT
      if not layout then
        return {}
      end
      if layout == "auto" then
        layout = vim.o.columns < 180 and "diff2_vertical" or "diff2_horizontal"
      end
      return {
        view = {
          default = { layout = layout },
        },
      }
    end,
    keys = {
      { "<leader>dc", "<cmd>DiffviewClose<cr>", desc = "Diffview Close" },
      { "<leader>do", "<cmd>DiffviewOpen<cr>", desc = "Diffview Open" },
      { "<leader>dm", "<cmd>DiffviewOpen main<cr>", desc = "Diffview main" },
    },
  },

  -- easy file navigation
  {
    "ThePrimeagen/harpoon",
    branch = "harpoon2",
    event = "VeryLazy",
    dependencies = { "nvim-lua/plenary.nvim" },
    config = function()
      local harpoon = require "harpoon"
      harpoon:setup {
        settings = {
          -- save menu on close
          sync_on_ui_close = true,
          save_on_toggle = true,
        },
      }
    end,
    --stylua: ignore
    keys = function()
      local harpoon = require("harpoon")
      return {
        { "<leader>H", function() harpoon:list():append() end, desc = "Add file to Harpoon" },
        { "<leader>h", function() harpoon.ui:toggle_quick_menu(harpoon:list()) end, desc = "File menu" },
        { "<leader>1", function() harpoon:list():select(1) end, desc = "File 1" },
        { "<leader>2", function() harpoon:list():select(2)  end, desc = "File 2" },
        { "<leader>3", function() harpoon:list():select(3)  end, desc = "File 3" },
        { "<leader>4", function() harpoon:list():select(4)  end, desc = "File 4" },
        { "<leader>5", function() harpoon:list():select(5)  end, desc = "File 5" },
      }
    end,
  },

  {
    "iamcco/markdown-preview.nvim",
    cmd = { "MarkdownPreviewToggle", "MarkdownPreview", "MarkdownPreviewStop" },
    ft = { "markdown" },
    build = "cd app && yarn install",
    init = function()
      vim.g.mkdp_filetypes = { "markdown" }
    end,
  },

  -- generate github links for the current file
  {
    "linrongbin16/gitlinker.nvim",
    enabled = false,
    lazy = "BufReadPost",
    dependencies = { "nvim-lua/plenary.nvim" },
    config = function()
      require("gitlinker").setup()
    end,
    --stylua: ignore
    keys = {
      { "<leader>gy", function() require("gitlinker").link({ action_callback = require("gitlinker.actions").copy_to_clipboard }) end, desc = "Link to Github" },
    },
  },

  {
    "folke/todo-comments.nvim",
    enabled = false,
    lazy = false,
    dependencies = { "nvim-lua/plenary.nvim" },
    opts = {
      signs = false,
      -- TODO = {
      --   alt = { "TODO", "todo" },
      -- },
      highlight = {
        pattern = [[.*<(KEYWORDS)\s* ]],
      },
    },
  },

  {
    "oysandvik94/curl.nvim",
    version = false,
    cmd = { "CurlOpen", "CurlCollection" },
    dependencies = {
      "nvim-lua/plenary.nvim",
    },
    config = true,
  },

  {
    "polarmutex/git-worktree.nvim",
    enabled = false,
    lazy = false,
    version = "^2",
    dependencies = { "nvim-lua/plenary.nvim" },
    keys = {
      {
        "<leader>gws",
        function()
          require("telescope").extensions.git_worktree.git_worktree()
        end,
        desc = "Switch Git Worktree",
      },
      {
        "<leader>gwc",
        function()
          require("telescope").extensions.git_worktree.create_git_worktree()
        end,
        desc = "Create Git Worktree",
      },
    },

    {
      "m4xshen/hardtime.nvim",
      enabled = false,
      lazy = false,
      dependencies = { "MunifTanjim/nui.nvim" },
    },
  },
}
