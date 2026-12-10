use strict;
use warnings;

use Test::More;
use Mojo::DOM;
use Mojo::URL;
use Text::Xslate;

{
    package Local::FilingHistoryContext;

    sub new { return bless {}, shift }
    sub config { return { piwik => { embed => 0 }, feature => { missing_image_delivery => 0 } } }
    sub fhe_lookup { return '' }
    sub isodate_as_short_string { return $_[1] }
    sub url_for {
        my ($self, $route, %params) = @_;
        return Mojo::URL->new('/company/12345678/filing-history/' . $params{filing_history_id} . '/document');
    }
}

sub render_filing {
    my (%overrides) = @_;
    my $item = {
        type                   => 'AA',
        date                   => '2023-01-01',
        transaction_id         => 'test-transaction',
        links                  => { document_metadata => '/document/test' },
        description_values     => { description => 'Accounts' },
        pages                  => 2,
        paper_filed            => 0,
        _xhtml_is_available    => 1,
        content_type           => '',
        %overrides,
    };

    my $renderer = Text::Xslate->new(
        path       => [ { 'company/filing_history/transaction_description.html.tx' => '<% $item.description_values.description %>' }, 'templates' ],
        syntax     => 'Kolon',
        tag_start  => '<%',
        tag_end    => '%>',
        line_start => '%',
        function   => {
            tl => sub { return $_[0] },
            ln => sub { return sprintf($_[2] == 1 ? $_[0] : $_[1], $_[2]) },
        },
    );

    return Mojo::DOM->new($renderer->render('company/filing_history/view_content.html.tx', {
        c                       => Local::FilingHistoryContext->new,
        company_filing_history  => { total_count => 1, items => [$item], filing_history_status => '' },
        image_service_active    => 1,
        entries_per_page        => 25,
        show_filing_type        => 0,
    }));
}

for my $filing_type ('AA', 'AAMD') {
    subtest "$filing_type accounts show HTML before PDF" => sub {
        my $page = render_filing(type => $filing_type);
        my $links = $page->find('#fhTable tr:nth-child(2) td:last-child a');

        is scalar(@$links), 2, 'two document links are shown';
        is $links->[0]->text, 'View HTML', 'HTML link comes first';
        like $links->[1]->text, qr/^View PDF\s*$/, 'PDF link comes second';
        is $links->[0]->attr('target'), '_blank', 'HTML opens in a new tab';
        like $links->[0]->all_text, qr/Accounts.*link opens in a new window/, 'HTML link includes accessible context';
        unlike $page->all_text, qr/Download iXBRL/, 'old link text is not shown';

        my $html_url = Mojo::URL->new($links->[0]->attr('href'));
        is $html_url->path->to_string, '/company/12345678/filing-history/test-transaction/document', 'HTML links to the filing document';
        is $html_url->query->param('format'), 'xhtml', 'HTML requests XHTML';
        is $html_url->query->param('download'), '0', 'HTML does not request a download';

        my $pdf_url = Mojo::URL->new($links->[1]->attr('href'));
        is $pdf_url->query->param('format'), 'pdf', 'PDF still requests PDF';
        is $pdf_url->query->param('download'), '0', 'PDF still opens without a download';
        is $links->[1]->attr('target'), '_blank', 'PDF still opens in a new tab';
    };
}

for my $case (
    ['paper filing', paper_filed => 1],
    ['XHTML unavailable', _xhtml_is_available => 0],
    ['non-account filing', type => 'TM01'],
    ['missing document metadata', links => {}],
    ['unknown content type', content_type => 'unknown'],
    ['ZIP filing', content_type => 'application/zip'],
) {
    my ($description, %overrides) = @$case;
    subtest "$description does not show HTML" => sub {
        my $page = render_filing(%overrides);
        unlike $page->all_text, qr/View HTML/, 'HTML link is absent';
        if ($description eq 'ZIP filing') {
            my $link = $page->at('#fhTable tr:nth-child(2) td:last-child a');
            is $link->text, 'Download ZIP', 'ZIP download remains available';
            is Mojo::URL->new($link->attr('href'))->query->param('download'), '1', 'ZIP still requests a download';
        }
    };
}

done_testing();