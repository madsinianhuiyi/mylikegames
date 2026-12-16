# Include the core's file and path helpers normally provided by a libretro host.
stararcade.a: $(OBJECTS)
	$(AR) rcs $@ $(OBJECTS)
