local ffi = require("ffi")
ffi.cdef[[
    struct curl_slist;
    void *curl_easy_init(void);
    int curl_easy_setopt(void *, int, ...);
    int curl_easy_perform(void *);
    const char *curl_easy_strerror(int);
    void curl_easy_cleanup(void *);
    struct curl_slist *curl_slist_append(struct curl_slist *, const char *);
    void curl_slist_free_all(struct curl_slist *);
    void *tmpfile(void);
    unsigned long fwrite(const void *, unsigned long, unsigned long, void *);
    int fseek(void *, long, int);
    int fclose(void *);
]]
