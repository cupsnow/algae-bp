/* $Id$
 *
 * @author joelai
 *
 * @file noname
 * @brief noname
 */

#include <iostream>
#include <unistd.h>
#include <getopt.h>
#include <ifaddrs.h>
#include <ctype.h>
#include <sys/types.h>
#include <sys/socket.h>
#include <sys/un.h>
#include <netinet/in.h>
#include <netinet/tcp.h> // For TCP_KEEPIDLE, TCP_KEEPINTVL, etc. (Linux)

#include "priv.h"

#include "mgmt.h"
#include "cli.h"
#include "ipc.h"
#ifdef USE_WIFIMGR
#  include "wifi.h"
#endif
#ifdef USE_V4L2
#  include "v4l2.h"
#endif
#ifdef USE_USB
#  include "usb.h"
#endif
#ifdef USE_BT
#  include "bt.h"
#  include "blegatt.h"
#endif

#ifdef USE_BLUEZ
#  include "bluez1.h"
#endif

static struct {
	void *ev_ctx;
	char quit;
	struct timespec cycle_ts, cycle_td;
	int log_level;
} impl;

static int test_mm1(void*,int,const char**) {
	char *mm;

	mm = (char*)aloe_calloc(3, 2);
	if (aloe_free(mm) != 0) {
		log_e("Sanity check unexpected aloe_free\n");
	}

	mm = (char*)aloe_calloc(3, 2);
	mm[6] = 'c';
	log_d("expect report overflow\n");
	if (aloe_free(mm) == 0) {
		log_e("Sanity check unexpected aloe_free\n");
	}
	return 1;
}

static void cycletime_cb(int fd, unsigned ev, void *arg) {
	struct timespec *cycle_ts = &impl.cycle_ts, *cycle_td = &impl.cycle_td;
	struct timespec ts;

	(void)fd;
	(void)ev;
	(void)arg;

	clock_gettime(CLOCK_REALTIME, &ts);

	if (cycle_ts->tv_sec != 0 && cycle_ts->tv_nsec != 0 // initial
			&& ALOE_TIMESEC_CMP(ts.tv_sec, ts.tv_nsec,
					cycle_ts->tv_sec, cycle_ts->tv_nsec) >= 0
					) {
		ALOE_TIMESEC_SUB(ts.tv_sec, ts.tv_nsec,
				cycle_ts->tv_sec, cycle_ts->tv_nsec,
				cycle_td->tv_sec, cycle_td->tv_nsec, 1000000000ul);
	}
	*cycle_ts = ts;
}

static int cli_cmd_cycle_time(void*, int, const char**) {
	struct timespec cycle_td = impl.cycle_td;
	uint64_t cycle_us = cycle_td.tv_sec * 1000000 + cycle_td.tv_nsec / 1000;

	log_d("cycle time %llu (microseconds)\n", (unsigned long long)cycle_us);
	return 0;
}

#ifdef USE_WIFIMGR
static int cli_cmd_wifi(void*, int argc, const char **argv) {
//	dump_argv(argc, argv);
	if (!wifi2_global) {
		// wifi wlx94186551a58a
		const char *iface = argc >= 2 ? argv[1] : NULL;
		wifi2_global = wifi2_init(impl.ev_ctx, iface);
		return 0;
	}

	return wifi2_cli(wifi2_global, argc, argv);
	return -1;
}
#endif // USE_WIFIMGR

static int cli_cmd_ifce(void*, int argc, const char **argv) {
	int ret = -1, r;
	struct sockaddr_in sin;
	struct ifaddrs *ifaddr = NULL;
	const char *ifce = (argc >= 2 ? argv[1] : NULL);

	if (getifaddrs(&ifaddr) != 0) {
		r = errno;
		log_e("getifaddrs -> %s\n", strerror(r));
		goto finally;
	}

	for (struct ifaddrs *ifa = ifaddr; ifa; ifa = ifa->ifa_next) {
		char str_buf[128];

		if (ifce && strcmp(ifa->ifa_name, ifce) != 0) {
			continue;
		}
		aloe_ifflag_str(str_buf, sizeof(str_buf), ifa->ifa_flags, NULL);
		log_d("%s; flags: 0x%x (%s)\n", ifa->ifa_name, ifa->ifa_flags, str_buf);
	}
	ret = 0;
finally:
	if (ifaddr) freeifaddrs(ifaddr);
	return ret;
}

/** cmd.
 *
 * example:
 * wext wlx94186551a58a
 */
static int cli_cmd_wext(void*, int argc, const char **argv) {
	char str_buf[256];
	const char *ifce = (argc >= 2 ? argv[1] : "wlan0");

	aloe_wext_info(ifce, str_buf, sizeof(str_buf));
	log_d("%s\n", str_buf);
	return 0;
}

static int cli_cmd_quit(void*, int argc, const char **argv) {
	(void)argc;
	(void)argv;

	impl.quit = 1;
	return 0;
}

static int cli_cmd_iflink(void*, int argc, const char **argv) {
	const char *iface;
	unsigned ifflag;
	char ifflag_str[128];
	int r;

	if (argc < 2) {
		log_e("Invalid argument\n");
		return -1;
	}
	iface = argv[1];
	if (argc >= 3) {
		if (strcasecmp(argv[2], "downup") == 0
				|| strcasecmp(argv[2], "0") == 0) {
			aloe_ifup(iface, 0);
			aloe_ifup(iface, 1);
		} else if (strcasecmp(argv[2], "down") == 0
				|| strcasecmp(argv[2], "0") == 0) {
			aloe_ifup(iface, 0);
		} else if (strcasecmp(argv[2], "up") == 0
				|| strcasecmp(argv[2], "1") == 0) {
			aloe_ifup(iface, 1);
		}
	}
	ifflag = 0;
	if ((r = aloe_ifflag(iface, &ifflag)) != 0) {
		log_e("Failed get ifflag\n");
		return -1;
	}
	aloe_ifflag_str(ifflag_str, sizeof(ifflag_str), ifflag, NULL);
	log_d("ifflag: %s (0x%x)\n", ifflag_str, ifflag);
	return 0;
}

static pid_t cmd_fork_exec(int argc, const char **argv) {
	char *argz[20];
	pid_t pid;
	int argv_cnt = aloe_arraysize(argz);

	if (argc < 1) {
		log_e("Invalid argument\n");
		return -1;
	}

	if (argc >= argv_cnt) {
		log_e("Insufficient argv\n");
		return -1;
	}

	memcpy(argz, argv, argc * sizeof(argz[0]));
	argz[argc] = NULL;
	pid = aloe_fork_execv(argz[0], argz);
	return pid;
}

static int cli_cmd_fork(void*, int argc, const char **argv) {
	pid_t pid;

	if (argc < 2) {
		log_e("Invalid argument\n");
		return -1;
	}

	if ((pid = cmd_fork_exec(argc - 1, &argv[1])) < 0) {
		return -1;
	}
	log_d("pid: %d\n", (int)pid);
	return 0;
}

static int cli_cmd_forkwait(void*, int argc, const char **argv) {
	pid_t pid;
	int r;

	if (argc < 2) {
		log_e("Invalid argument\n");
		return -1;
	}

	if ((pid = cmd_fork_exec(argc - 1, &argv[1])) < 0) {
		return -1;
	}
	r = aloe_waitpid(pid);
	log_d("%s (%d) -> %d\n", argv[1], (int)pid, r);
	return r;
}

#ifdef USE_V4L2
static int cli_cmd_v4l2(void*, int argc, const char **argv) {
//	dump_argv(argc, argv);
	if (!v4l2_global) {
		// wifi wlx94186551a58a
		const char *capdev = argc >= 2 ? argv[1] : NULL;
		v4l2_global = v4l2_init(impl.ev_ctx, capdev);
		return 0;
	}

	return v4l2_cli(v4l2_global, argc, argv);
	return -1;
}
#endif // USE_V4L2

static void tester_proc2(void *args) {
	int *msg_seq = (int*)args;

	log_d("seq: %d\n", msg_seq ? *msg_seq : 0);
}

static void* tester_ipc(void *args) {
	int r = -1, seq = 0, msg_seq;

	(void)args;

	while (1) {
		if ((r = ipc1_register_callback(ipc_global, &msg_seq, &tester_proc2,
				&msg_seq)) != 0) {
			log_e("failed write to ipc1\n");
			goto finally;
		}
		log_d("seq %d, msg_seq %d sent\n", seq, msg_seq);
		seq++;
		sleep(1);
	}
finally:
	return (void*)(unsigned long)r;
}

enum {
	opt_key_reflags = 0x201,
	opt_key_ctrlpath,
	opt_key_ctrlport,
	opt_key_max
};

// staring with '+' to parse sub command, instead of permute non-options
static const char opt_short[] = "+hv";

static struct option opt_long[] = {
	{"help", no_argument, NULL, 'h'},
	{"verbose", no_argument, NULL, 'v'},
	{"ctrlpath", required_argument, NULL, opt_key_ctrlpath},
	{"ctrlport", required_argument, NULL, opt_key_ctrlport},
	{0},
};

static const char svr_opt_short[] = "hv";

static struct option svr_opt_long[] = {
	{"help", no_argument, NULL, 'h'},
	{"verbose", no_argument, NULL, 'v'},
	{"ctrlpath", required_argument, NULL, opt_key_ctrlpath},
	{"ctrlport", required_argument, NULL, opt_key_ctrlport},
	{0},
};

static const char cln_opt_short[] = "hv";

static struct option cln_opt_long[] = {
	{"help", no_argument, NULL, 'h'},
	{"verbose", no_argument, NULL, 'v'},
	{"ctrlpath", required_argument, NULL, opt_key_ctrlpath},
	{"ctrlport", required_argument, NULL, opt_key_ctrlport},
	{0},
};

static void help(int argc, const char **argv) {
	int i;

//	dump_argv(argc, argv)

	fprintf(stdout,
"COMMAND\n"
"    %s [OPTIONS] [COMMAND] [OPTIONS] [APPLET]\n"
"\n"
"OPTIONS\n"
"    -h, --help          Show help\n"
"    -v, --verbose       Verbose output (default mimic debug and more)\n"
"    --ctrlpath=<FILE>   Start admin service, unix socket FILE for control\n"
"        interface\n"
"    --ctrlport=<PORT>   Start admin service, bound PORT for control\n"
"        interface\n"
"\n", ((argc > 0) && argv && argv[0] ? argv[0] : "Program"));
}

static int svr_main(int argc, const char **argv) {
	union {
		unsigned u_val;
		struct {
			unsigned opt_help: 1;
		};
	} opt_exit = {};
	int ret = -1, opt_op, opt_idx, i;
	pthread_t tester = {};
	void *mgmt = NULL;

//	dump_argv2(argc - optind, argv + optind, "svr ");

	while ((opt_op = getopt_long(argc, (char* const*)argv,
			opt_short, opt_long, &opt_idx)) != -1) {
#if 1
		{
			char c[2] = {};
			c[0] = isprint(opt_op) ? opt_op : '\0';
			log_d("opt_op: 0x%x(%s)\n", opt_op, c);
		}
#endif
		if (opt_op == 'h') {
			opt_exit.opt_help = 1;
			continue;
		}
		if (opt_op == opt_key_ctrlpath) {
//			ctrl_path = optarg;
			continue;
		}
		if (opt_op == opt_key_ctrlport) {
//			ctrl_port = strtol(optarg, NULL, 10);
			continue;
		}
		if (opt_op == 'v') {
			/*if (impl.log_level < aloe_log_level_verb) */impl.log_level++;
			continue;
		}
	}

//	if (optind < argc) {
//		dump_argv2(argc - optind, argv + optind, "nonoptions ");
//	}

	if (opt_exit.u_val) {
		if (opt_exit.opt_help) help(argc, argv);
		goto finally;
	}

	if (0) {
		cli1_test1();
		goto finally;
	}

	if ((impl.ev_ctx = aloe_evb2_create()) == NULL) {
		log_e("Failure alloc ev_ctx\n");
		goto finally;
	}

	mgmt = mgmt1_init(impl.ev_ctx, "mgmt1.socket");
	cli_global = cli1_init(impl.ev_ctx);
	ipc_global = ipc1_init(impl.ev_ctx);

#if 1
	if (aloe_evb2_add_timer(impl.ev_ctx, 0, &cycletime_cb, NULL) == NULL) {
		log_e("Failure aloe_evb2_add_timer\n");
		goto finally;
	}
	cli1_cmd_add(cli_global, "cycle_time", &cli_cmd_cycle_time, NULL, "event cycle time");
#endif

#ifdef USE_WIFIMGR
	wifi2_global = wifi2_init(impl.ev_ctx, NULL);
	cli1_cmd_add(cli_global, "wifi", &cli_cmd_wifi, NULL, "wifi manager");
	cli1_cmd_add(cli_global, "wpacmd", &cli_cmd_wifi, NULL, "wifi manager");
#endif

#if 0
	pthread_create(&tester, NULL, &tester_ipc, NULL);
#endif

	cli1_cmd_add(cli_global, "wext", &cli_cmd_wext, NULL, "wext [ifce] -> wireless extension info");
	cli1_cmd_add(cli_global, "ifce", &cli_cmd_ifce, NULL, "ifce [ifce] -> net interface info");
	cli1_cmd_add(cli_global, "quit", &cli_cmd_quit, NULL, "quit -> quit program");
	cli1_cmd_add(cli_global, "exit", &cli_cmd_quit, NULL, "exit -> quit program");
	cli1_cmd_add(cli_global, "iflink", &cli_cmd_iflink, NULL, "iflink <ifce> [down | up | 0 | 1] -> Set Interface down or up");
	cli1_cmd_add(cli_global, "q", &cli_cmd_quit, NULL, "q -> quit program");
	cli1_cmd_add(cli_global, "fork", &cli_cmd_fork, NULL, "fork -> fork to execute program");
	cli1_cmd_add(cli_global, "forkwait", &cli_cmd_forkwait, NULL, "forkwait -> fork to execute program");

#ifdef USE_V4L2
	v4l2_global = v4l2_init(impl.ev_ctx, "/dev/video10");
	cli1_cmd_add(cli_global, "v4l2", &cli_cmd_v4l2, NULL, "v4l2 manager");
#endif

#ifdef USE_USB
	usb_global = usb_init(impl.ev_ctx);
	cli1_cmd_add(cli_global, "usb", &cli_cmd_usb, NULL, "usb manager");
#endif

#ifdef USE_BT
	bt_global = bt_init(impl.ev_ctx);
	cli1_cmd_add(cli_global, "btrfcomm", &cli_cmd_btrfcomm, NULL,
			"btrfcomm up | discoverable on|off | listen [ch] | connect <bdaddr> [ch] | send <text> | close");
	blegatt_global = blegatt_init(impl.ev_ctx);
	cli1_cmd_add(cli_global, "blegatt", &cli_cmd_blegatt, NULL,
			"blegatt up | advertise on|off | notify <text> | close");
#endif

#ifdef USE_BLUEZ
	bluez1_global = bluez1_init(impl.ev_ctx);
	cli1_cmd_add(cli_global, "bluez1", &cli_cmd_bluez1, NULL,
			"bluez1 start [adapter-path] | stop | pair <device-path> | send <text> | notify <text>");
#endif

	while (!impl.quit) {
		aloe_evb2_run_once(impl.ev_ctx, ALOE_EVB2_INFINITE);
	}
	ret = 0;
finally:
#ifdef USE_BLUEZ
	if (bluez1_global) bluez1_destroy(bluez1_global);
#endif
	if (mgmt) mgmt1_destroy(mgmt);
	if (cli_global) cli1_destroy(cli_global);
	if (ipc_global) ipc1_destroy(ipc_global);
#ifdef USE_V4L2
	if (v4l2_global) v4l2_destroy(v4l2_global);
#endif
#ifdef USE_USB
	if (usb_global) usb_destroy(usb_global);
#endif
#ifdef USE_BT
	if (bt_global) bt_destroy(bt_global);
	if (blegatt_global) blegatt_destroy(blegatt_global);
#endif
	return ret;
}

static void cln_help(int argc, const char **argv) {
	int i;

//	dump_argv(argc, argv)

	fprintf(stdout,
"CLIENT\n"
"    %s CLIENT [OPTIONS]\n"
"\n"
"OPTIONS\n"
"    -h, --help          Show help\n"
"\n", ((argc > 0) && argv && argv[0] ? argv[0] : "Program"));
}

static int cln_main(int argc, const char **argv) {
	union {
		unsigned u_val;
		struct {
			unsigned opt_help: 1;
		};
	} opt_exit = {};
	int ret = -1, opt_op, opt_idx, i, opt_subcmd = -1;

//	dump_argv2(argc - optind, argv + optind, "cln ");

	while ((opt_op = getopt_long(argc, (char* const*)argv,
			cln_opt_short, cln_opt_long, &opt_idx)) != -1) {
#if 1
		{
			char c[2] = {};
			c[0] = isprint(opt_op) ? opt_op : '\0';
			log_d("opt_op: 0x%x(%s)\n", opt_op, c);
		}
#endif
		if (opt_op == 'h') {
			opt_exit.opt_help = 1;
			continue;
		}
		if (opt_op == 'v') {
			/*if (impl.log_level < aloe_log_level_verb) */impl.log_level++;
			continue;
		}
	}

//	if (optind < argc) {
//		dump_argv2(argc - optind, argv + optind, "nonoptions ");
//	}

	if (opt_exit.u_val) {
		if (opt_exit.opt_help) cln_help(argc, argv);
		goto finally;
	}
	ret = 0;
finally:
	return ret;
}

int main(int argc, const char **argv) {
	union {
		unsigned u_val;
		struct {
			unsigned opt_help: 1;
		};
	} opt_exit = {};
	int ret = -1, opt_op, opt_idx, i, opt_subcmd = -1;

	log_d("%s\n", aloe_version(NULL, 0));

	optind = 0;
//	dump_argv2(argc - optind, argv + optind);

	while ((opt_op = getopt_long(argc, (char* const*)argv,
			opt_short, opt_long, &opt_idx)) != -1) {
#if 1
		{
			char c[2] = {};
			c[0] = isprint(opt_op) ? opt_op : '\0';
			log_d("opt_op: 0x%x(%s)\n", opt_op, c);
		}
#endif
		if (opt_op == 'h') {
			opt_exit.opt_help = 1;
			continue;
		}
		if (opt_op == 'v') {
			/*if (impl.log_level < aloe_log_level_verb) */impl.log_level++;
			continue;
		}
	}

	if (opt_exit.u_val) {
		if (opt_exit.opt_help) help(argc, argv);
		goto finally;
	}

	if (optind < argc) {
		const char *subcmd;

//		dump_argv2(argc - optind, argv + optind, "subcmd ");

		opt_subcmd = optind;
		subcmd = argv[optind];
		if (strcasecmp(subcmd, "client") == 0
				|| strcasecmp(subcmd, "cln") == 0) {
			optind++;
			ret = cln_main(argc, argv);
			goto finally;
		}
		if (strcasecmp(subcmd, "server") == 0
				|| strcasecmp(subcmd, "svr") == 0
				|| strcasecmp(subcmd, "svc") == 0) {
			optind++;
			ret = svr_main(argc, argv);
			goto finally;
		}
		log_e("Invalid COMMAND: %s\n", subcmd);
		goto finally;
	}
	ret = svr_main(argc, argv);
finally:
	if (impl.ev_ctx) {
		aloe_evb2_destroy(impl.ev_ctx);
	}
	return ret;
}
