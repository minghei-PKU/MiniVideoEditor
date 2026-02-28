# Mini Video Editor 🎬

A lightweight, interactive video editing desktop application built entirely in MATLAB. This project provides a graphical user interface (GUI) that allows users to seamlessly import, arrange, and mix images and video clips, apply a variety of rich transition effects, preview the timeline in real-time, and export the final sequence as an MP4 video.

## Features

- **Interactive GUI Timeline:** Built with MATLAB's modern UI components (`uifigure`, `uitable`), allowing users to easily manage media items, adjust durations, and reorder clips.
- **Media Mixing:** Support for combining both static images (JPG, PNG, BMP, etc.) and video files (MP4, AVI, MOV) into a unified timeline.
- **Rich Visual Effects:** Includes over 10 built-in entry, exit, and transition effects:
  - Blur In / Blur Out
  - Blur Transition
  - Zoom Blur
  - Motion Blur
  - Radial Blur
  - Vertical Blur
  - Page Flip Blur
  - Split Rotate
  - Gradient Blur
  - Sharpen
- **Real-Time Preview:** A built-in canvas player powered by MATLAB timers for smooth, dynamic previewing of your edits before rendering.
- **Automated Preprocessing:** Automatically resizes, pads (center-pad with black borders), and standardizes all imported media to a uniform resolution (default 600p height) and frame rate (default 30 fps).
- **MP4 Export:** Renders the overlapping transition logic and exports the final timeline directly to a high-quality `.mp4` file.

## Prerequisites

To run this application, you will need:
- **MATLAB** (R2018b or later is recommended for full `uifigure` support).
- **Image Processing Toolbox** (required for `imgaussfilt`, `imresize`, `imtranslate`, `imrotate`, etc.).
- *(Optional)* **Computer Vision Toolbox** (for advanced video reading/writing capabilities, though base MATLAB `VideoReader`/`VideoWriter` usually suffices).

## Quick Start

1. **Clone the repository:**
   ```bash
   git clone [https://github.com/yourusername/mini-video-editor.git](https://github.com/yourusername/mini-video-editor.git)# MiniVideoEditor
