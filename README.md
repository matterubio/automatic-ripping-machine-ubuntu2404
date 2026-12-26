# automatic-ripping-machine-ubuntu2404
This is a custom build of Automatic Ripping Machine for Intel 13th+ gen iGPUs. It uses Ubuntu 24.04 as a base (to capture VA-API 1.20.0), and includes all the source-built libraries for QuickSync on 13th+-gen Intel iGPUs, including HandBrakeCLI 1.9.2 compiled for QSV (see my packages page for the pre-compiled version). 

# Build Instructions
Download the code. Install Docker and Docker Compose. Build with "docker build".

# Disclaimer
I'm pretty Python proficient but a lot of debugging was done with AI (Google Gemini) so I cannot take all the credit.

[Automatic Ripping Machine (ARM)](https://github.com/automatic-ripping-machine/automatic-ripping-machine) is not my project. Check out the official source and support this project's hopeful eventual update to make my project obsolete.

This project relies on a custom build from source of [HandBrakeCLI](https://github.com/HandBrake/HandBrake) for video transcoding.
