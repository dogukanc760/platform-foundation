# Build with a reviewed, digest-pinned base containing Python 3.11+, Git and CA roots.
ARG BASE_IMAGE
FROM ${BASE_IMAGE}
USER root
COPY dist/ /usr/local/bin/
COPY tools/ /opt/platform/tools/
COPY management/atlantis-entry /opt/platform/bin/atlantis-entry
RUN chmod 0555 /opt/platform/bin/atlantis-entry /usr/local/bin/* && \
    python3 -m py_compile /opt/platform/tools/runtime.py /opt/platform/tools/runner.py && \
    git --version && terraform version && kubectl version --client && atlantis version
ENV PYTHONDONTWRITEBYTECODE=1
USER 1000:1000
ENTRYPOINT ["/usr/local/bin/atlantis"]
CMD ["server"]
