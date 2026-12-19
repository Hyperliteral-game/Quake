@echo off
qbsp -gamedir "Z:\vkQuake\Windows\VisualStudio\Build-vkQuake\x64\Release\Out" -notex "scripted.map"
vis -fast "scripted.bsp"
light -extra "scripted.bsp"
echo "Now copy scripted.bsp to your map folder"