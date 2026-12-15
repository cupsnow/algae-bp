
run test
----

    # nfs host
    ./devsync.sh -m2

    # start ko
    /etc/init.d/graphic start

    # test shell
    sh -l

    # mesa setenv
    . /media/02_dev/algae-ws/algae-bp/prebuilt/bp/common/sbin/setenv_graphic.sh
    . /media/02_dev/algae-ws/algae-bp/prebuilt/qemuarm64/common/sbin/setenv_graphic.sh

    . _pri_mesa3d_preset=sw /media/02_dev/algae-ws/algae-bp/prebuilt/bp/common/sbin/setenv_graphic.sh


    # gpu test
    /media/02_dev/algae-ws/algae-bp/package/tester_gl2/out/test_triangle
    /media/02_dev/algae-ws/build/kmscube-bp/kmscube


    # kmscube test gpu
    (
        unset MESA_LOADER_DRIVER_OVERRIDE GBM_ALWAYS_SOFTWARE
        unset LIBGL_ALWAYS_SOFTWARE GALLIUM_DRIVER
        EGL_PLATFORM=gbm EGL_LOG_LEVEL=debug LIBGL_DEBUG=verbose \
            /media/02_dev/algae-ws/build/kmscube-bp/kmscube -D /dev/dri/card0 2>&1
    ) | tee /media/dw/kmscube-gbm.log
